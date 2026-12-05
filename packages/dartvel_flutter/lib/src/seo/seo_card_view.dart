/// The link-preview card a page unfurls as, drawn by the app itself.
///
/// `dartvel build web` / `web-server` open every public route in Chrome for
/// the SSR-first capture. While a route is open there, the build photographs
/// it and asks the running app to draw its card ([DVSeoCardView]) at
/// 1200 x 630, in the app's own theme and fonts, then photographs that: the
/// card is a Flutter widget like any page, so an app can replace it with its
/// own ([DVSeoCard.builder] for one page, [DVSeoCardView.template] for all).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dartvel_core/dartvel.dart'
    show DVSeoCard, DVSeoCardLayout, dvSeoCardHeadline, dvSeoCardSubline;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// Draws a whole card from its [DVSeoCardContent].
typedef DVSeoCardBuilder = Widget Function(
    BuildContext context, DVSeoCardContent card);

/// Everything a card shows, resolved: the merged card settings, the words
/// and the pictures. What a custom card builder is handed.
class DVSeoCardContent {
  const DVSeoCardContent({
    required this.headline,
    required this.siteName,
    this.subline,
    this.eyebrow,
    this.logo,
    this.screenshot,
    this.picture,
    this.card = const DVSeoCard(),
  });

  /// The words and pictures for a page titled [title], with [card] (the page's
  /// settings merged over the app's) deciding what it overrides: a value set
  /// in [card] wins, an unset one is derived from the page.
  factory DVSeoCardContent.resolve({
    required String title,
    String? description,
    required String siteName,
    DVSeoCard? card,
    ImageProvider? logo,
    ImageProvider? screenshot,
    ImageProvider? Function(String source)? imageFor,
  }) {
    final DVSeoCard settings = card ?? const DVSeoCard();
    String headline = settings.headline ?? dvSeoCardHeadline(title, siteName);
    String? eyebrow = settings.eyebrow;
    String? subline = settings.subline;
    // A page called a word or two ("Pricing", "Dartvel Cloud") is named, not
    // described: the name becomes the eyebrow and the description's first
    // sentence the headline, so the card says what the page is for. Only
    // when the page set none of the three itself.
    final String? lead = dvSeoCardSubline(description, headline: headline);
    if (settings.headline == null &&
        eyebrow == null &&
        subline == null &&
        lead != null &&
        headline.split(RegExp(r'\s+')).length <= 3 &&
        lead.split(RegExp(r'\s+')).length >= 4) {
      eyebrow = headline;
      final int colon = lead.indexOf(': ');
      if (colon > 0 &&
          lead.substring(0, colon).split(' ').length >= 4 &&
          lead.substring(colon + 2).split(' ').length >= 3) {
        // The point before the colon, the detail after it.
        headline = lead.substring(0, colon);
        final String detail = lead.substring(colon + 2);
        subline = detail[0].toUpperCase() + detail.substring(1);
      } else {
        headline = lead;
        final String rest = (description ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
        final int after = rest.indexOf(lead);
        subline = after < 0 ? null : dvSeoCardSubline(rest.substring(after + lead.length));
      }
    } else {
      subline ??= lead;
    }
    ImageProvider? resolve(String? source) =>
        source == null || source.isEmpty
            ? null
            : (imageFor ?? _networkImage)(source);
    return DVSeoCardContent(
      headline: headline,
      subline: subline,
      eyebrow: eyebrow,
      siteName: siteName,
      logo: resolve(settings.logo) ?? logo,
      screenshot: screenshot,
      picture: resolve(settings.image),
      card: settings,
    );
  }

  static ImageProvider _networkImage(String source) => NetworkImage(source);

  final String headline;
  final String? subline;
  final String? eyebrow;
  final String siteName;

  /// The app's logo: `card.logo`, else the app icon.
  final ImageProvider? logo;

  /// The page as a visitor sees it, at 1280 x 800.
  final ImageProvider? screenshot;

  /// `card.image`: a picture in the screenshot's place.
  final ImageProvider? picture;

  /// The merged settings: layout, colours, font, sizes.
  final DVSeoCard card;

  /// What the card shows as its picture: [picture], else [screenshot].
  ImageProvider? get shownPicture => picture ?? screenshot;

  /// Every picture the card draws, for waiting on before it is photographed.
  List<ImageProvider> get images => <ImageProvider>[
        if (logo != null) logo!,
        if (card.layout != DVSeoCardLayout.text && shownPicture != null)
          shownPicture!,
      ];
}

/// A headline set to fit its box: the size, the box width the lines balance
/// at, how many lines, and how tall.
class DVHeadlineFit {
  const DVHeadlineFit(
      {required this.fontSize,
      required this.width,
      required this.lines,
      required this.height});

  final double fontSize;
  final double width;
  final int lines;
  final double height;
}

/// [text] in [style] at the largest size from [maxSize] down to [minSize]
/// that fits [maxWidth] x [maxHeight] in at most [maxLines] lines with no word
/// broken, then narrowed to the smallest width that keeps the same number of
/// lines, so the lines come out even rather than one full line over a lonely
/// word.
DVHeadlineFit dvFitHeadline(
  String text,
  TextStyle style, {
  required double maxWidth,
  required double maxHeight,
  double maxSize = 68,
  double minSize = 36,
  int maxLines = 3,
}) {
  final List<String> words =
      text.split(RegExp(r'\s+')).where((String w) => w.isNotEmpty).toList();
  TextPainter paint(double size, double width) => TextPainter(
        text: TextSpan(text: text, style: style.copyWith(fontSize: size)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
  double widestWord(double size) {
    double widest = 0;
    for (final String word in words) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: word, style: style.copyWith(fontSize: size)),
        textDirection: TextDirection.ltr,
      )..layout();
      widest = math.max(widest, painter.width);
    }
    return widest;
  }

  double size = maxSize;
  TextPainter painter = paint(size, maxWidth);
  while (size > minSize) {
    final int lines = painter.computeLineMetrics().length;
    if (lines <= maxLines &&
        painter.height <= maxHeight &&
        widestWord(size) <= maxWidth) {
      break;
    }
    size = math.max(minSize, size - 2);
    painter = paint(size, maxWidth);
  }
  final int lines = painter.computeLineMetrics().length;
  // Balance: the narrowest box that keeps the line count, never narrower
  // than the widest word.
  double low = math.max(maxWidth / 2, widestWord(size));
  double high = maxWidth;
  if (lines > 1 && low < high) {
    for (int step = 0; step < 12; step++) {
      final double middle = (low + high) / 2;
      if (paint(size, middle).computeLineMetrics().length <= lines) {
        high = middle;
      } else {
        low = middle;
      }
    }
  }
  final double width = lines > 1 ? math.min(maxWidth, high.ceilToDouble() + 1) : maxWidth;
  final TextPainter settled = paint(size, width);
  return DVHeadlineFit(
    fontSize: size,
    width: width,
    lines: settled.computeLineMetrics().length,
    height: settled.height,
  );
}

/// [text] cut at a word to fit one line of [width], with an ellipsis when cut.
String dvOneLine(String text, TextStyle style, double width) {
  bool fits(String candidate) => !(TextPainter(
        text: TextSpan(text: candidate, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: width))
          .didExceedMaxLines;
  if (fits(text)) return text;
  // The longest run of whole clauses that fits: it reads as finished, where
  // a phrase cut at a word does not.
  final List<int> clauseEnds = <int>[
    for (final RegExpMatch m in RegExp('[,;:\u2013\u2014](?=\\s)').allMatches(text)) m.start,
  ];
  for (final int end in clauseEnds.reversed) {
    final String candidate = text.substring(0, end).trim();
    if (candidate.split(' ').length >= 4 && fits(candidate)) return candidate;
  }
  final List<String> words = text.split(' ');
  for (int count = words.length - 1; count > 0; count--) {
    final String candidate =
        '${words.take(count).join(' ').replaceAll(RegExp(r'[,;:.\-\u2013\u2014]+$'), '')}\u2026';
    if (fits(candidate)) return candidate;
  }
  return words.first;
}

/// A page's link-preview card at 1200 x 630.
///
/// Draws [content] with the card's builder when it has one, else with the
/// app-wide [template] when one is set, else with the built-in template. The
/// colours and the font default to the app's theme: the surface, onSurface
/// and primary colours, and the display font.
class DVSeoCardView extends StatelessWidget {
  const DVSeoCardView({super.key, required this.content});

  final DVSeoCardContent content;

  /// Draws every card in the app that has no builder of its own. Set it in a
  /// `@DVBoot` function: `DVSeoCardView.template = myCard;`.
  static DVSeoCardBuilder? template;

  @override
  Widget build(BuildContext context) {
    final Function? own = content.card.builder;
    final DVSeoCardBuilder? custom =
        own is DVSeoCardBuilder ? own : template;
    assert(own == null || own is DVSeoCardBuilder,
        'DVSeoCard.builder is a Widget Function(BuildContext, DVSeoCardContent)');
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: SizedBox(
        width: 1200,
        height: 630,
        // Text in an overlay has no Material above it to give it a style.
        child: Material(
          type: .transparency,
          child: custom != null
              ? custom(context, content)
              : _DVSeoCardTemplate(content: content),
        ),
      ),
    );
  }
}

class _DVSeoCardTemplate extends StatelessWidget {
  const _DVSeoCardTemplate({required this.content});

  final DVSeoCardContent content;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DVSeoCard card = content.card;
    final Color background = card.background != null ? Color(card.background!) : scheme.surface;
    final Color foreground = card.foreground != null ? Color(card.foreground!) : scheme.onSurface;
    final Color accent = card.accent != null ? Color(card.accent!) : scheme.primary;
    final Color muted = Color.lerp(foreground, background, 0.32)!;
    final String? family = card.font ??
        theme.textTheme.displayLarge?.fontFamily ??
        theme.textTheme.bodyLarge?.fontFamily;
    final double padding = card.padding ?? 64;
    final DVSeoCardLayout layout = card.layout ?? DVSeoCardLayout.screenshot;
    final ImageProvider? picture = layout == DVSeoCardLayout.text ? null : content.shownPicture;
    final bool fullBleed = layout == DVSeoCardLayout.fullBleed && picture != null;
    final bool beside = layout == DVSeoCardLayout.screenshot && picture != null;

    final double textWidth = beside ? 600 - padding : 1200 - padding * 2 - (fullBleed ? 380 : 0);
    final double baseSize = card.headlineSize ?? 68;
    final double maxSize = beside ? baseSize : baseSize * 1.18;
    final TextStyle headlineStyle = TextStyle(
      fontFamily: family,
      fontWeight: FontWeight.w800,
      height: 1.08,
      letterSpacing: -0.02 * maxSize,
      color: foreground,
    );
    const double brandRow = 44;
    final double sublineSize = beside ? 24 : 27;
    final double eyebrowSpace = content.eyebrow == null ? 0 : 40;
    final double available = 630 - padding * 2 - brandRow - 48 - eyebrowSpace - (content.subline == null ? 0 : sublineSize * 1.4 + 20);
    final DVHeadlineFit fit = dvFitHeadline(
      content.headline,
      headlineStyle,
      maxWidth: textWidth,
      maxHeight: available,
      maxSize: maxSize,
      minSize: 36,
      maxLines: beside ? 4 : 3,
    );
    final TextStyle sublineStyle = TextStyle(
      fontFamily: family,
      fontSize: sublineSize,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: muted,
    );

    final Widget words = SizedBox(
      width: textWidth,
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: <Widget>[
          if (content.eyebrow != null) ...<Widget>[
            Text(
              content.eyebrow!.toUpperCase(),
              maxLines: 1,
              overflow: .ellipsis,
              style: TextStyle(
                fontFamily: family,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 18 * 0.12,
                color: accent,
              ),
            ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            width: fit.width,
            child: Text(
              content.headline,
              style: headlineStyle.copyWith(
                  fontSize: fit.fontSize, letterSpacing: -0.02 * fit.fontSize),
            ),
          ),
          if (content.subline != null) ...<Widget>[
            const SizedBox(height: 20),
            Text(
              dvOneLine(content.subline!, sublineStyle, textWidth),
              maxLines: 1,
              style: sublineStyle,
            ),
          ],
        ],
      ),
    );

    final Widget brand = Row(
      mainAxisSize: .min,
      children: <Widget>[
        if (content.logo != null) ...<Widget>[
          ClipRRect(
            borderRadius: .circular(10),
            child: Image(image: content.logo!, width: brandRow, height: brandRow, fit: .contain),
          ),
          const SizedBox(width: 14),
        ],
        Text(
          content.siteName,
          style: TextStyle(
            fontFamily: family,
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: foreground,
          ),
        ),
      ],
    );

    return ColoredBox(
      key: const ValueKey<String>('dv-seo-card-background'),
      color: background,
      child: Stack(
        clipBehavior: .hardEdge,
        children: <Widget>[
          // A soft wash of the accent behind the picture: the brand's colour
          // without a second flat block.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: beside ? const Alignment(0.75, 0.35) : const Alignment(0.9, -0.9),
                  radius: 1.1,
                  colors: <Color>[
                    accent.withValues(alpha: theme.brightness == .dark ? 0.22 : 0.12),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          if (fullBleed) ...<Widget>[
            Positioned.fill(
              child: Image(
                key: const ValueKey<String>('dv-seo-card-picture'),
                image: picture,
                fit: .cover,
                alignment: .topCenter,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      background.withValues(alpha: 0.96),
                      background.withValues(alpha: 0.84),
                      background.withValues(alpha: 0.18),
                    ],
                    stops: const <double>[0, 0.5, 1],
                  ),
                ),
              ),
            ),
          ],
          if (beside)
            Positioned(
              left: 640,
              top: 150,
              width: 784,
              height: 490,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: .circular(16),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: theme.brightness == .dark ? 0.5 : 0.18),
                      blurRadius: 48,
                      offset: const Offset(0, 20),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: .circular(16),
                  child: DecoratedBox(
                    position: .foreground,
                    decoration: BoxDecoration(
                      borderRadius: .circular(16),
                      border: Border.all(color: foreground.withValues(alpha: 0.10), width: 1.5),
                    ),
                    child: Image(
                      key: const ValueKey<String>('dv-seo-card-picture'),
                      image: picture,
                      fit: .cover,
                      alignment: .topLeft,
                    ),
                  ),
                ),
              ),
            ),
          if (layout == DVSeoCardLayout.text && content.logo != null)
            Positioned(
              right: -90,
              bottom: -90,
              child: Opacity(
                opacity: 0.07,
                child: Image(image: content.logo!, width: 420, height: 420),
              ),
            ),
          Positioned(left: padding, top: padding, child: brand),
          Positioned(
            left: padding,
            top: padding + brandRow + 24,
            bottom: padding,
            width: textWidth,
            child: Align(alignment: .centerLeft, child: words),
          ),
        ],
      ),
    );
  }
}

/// Waits until every picture [content] draws has decoded: the build
/// photographs the card once this completes and a frame has been drawn.
Future<void> dvPrecacheSeoCard(BuildContext context, DVSeoCardContent content) async {
  await Future.wait(<Future<void>>[
    for (final ImageProvider image in content.images)
      precacheImage(image, context, onError: (Object _, StackTrace? _) {}),
  ]);
}


/// What the page on screen says about itself, as its SEO merged over the
/// app's: recorded by `DartvelSeo` each time it applies a page's head, read
/// by the build's capture to draw that page's card. The same merge the tab's
/// title and meta tags come from, so a card never disagrees with them.
class DVSeoCardPage {
  const DVSeoCardPage({
    this.title,
    this.description,
    this.siteName,
    this.pageImage,
    this.card,
  });

  final String? title;
  final String? description;
  final String? siteName;

  /// The image the page itself set (not the app's `seo.image`): it wins over
  /// a drawn card.
  final String? pageImage;

  /// The page's card settings merged over the app's.
  final DVSeoCard? card;

  /// The page most recently shown.
  static DVSeoCardPage? current;

  /// The app's own card settings (`dartvel.seo.card`), for a page that
  /// applies no SEO of its own: a sign-in or sitemap page the framework draws.
  static DVSeoCard? appDefaults;
}

/// What the build should do for the page on screen: `{state: 'off'}` when
/// its card is turned off, `{state: 'image', image}` when the page set its own
/// picture, `{state: 'render', scheme, card}` to draw one: in the app's settings
/// when the page applied no SEO of its own.
Map<String, Object?> dvSeoCardPlan([DVSeoCardPage? page]) {
  // A page that applied no SEO of its own still gets a card, in the app's
  // settings, with the title its head carries.
  final DVSeoCardPage shown =
      page ?? DVSeoCardPage.current ?? DVSeoCardPage(card: DVSeoCardPage.appDefaults);
  final DVSeoCard card = shown.card ?? const DVSeoCard();
  if (!card.isEnabled) return const <String, Object?>{'state': 'off'};
  final String? image = shown.pageImage;
  if (image != null && image.trim().isNotEmpty) {
    return <String, Object?>{'state': 'image', 'image': image.trim()};
  }
  return <String, Object?>{
    'state': 'render',
    'scheme': card.scheme?.name ?? 'light',
    'card': card.toJson(),
    'title': shown.title,
    'description': shown.description,
  };
}

OverlayEntry? _cardEntry;

/// Whether the card [dvSeoCardShow] put up has its pictures decoded and has
/// been drawn.
bool dvSeoCardReady = false;

/// Puts the card for the page on screen over it, from the build's [input]
/// (JSON: `title`, `description`, `siteName`, and `screenshot` and `logo` as
/// base64 PNG or JPEG), merged with what the page and the app set.
void dvSeoCardShow(GoRouter router, String input) {
  dvSeoCardHide();
  final OverlayState? overlay =
      router.routerDelegate.navigatorKey.currentState?.overlay;
  if (overlay == null) return;
  final Map<String, Object?> data =
      (jsonDecode(input) as Map<Object?, Object?>).cast<String, Object?>();
  final DVSeoCardPage? page = DVSeoCardPage.current;
  ImageProvider? bytes(Object? value) =>
      value is String && value.isNotEmpty ? MemoryImage(base64Decode(value)) : null;
  final DVSeoCardContent content = DVSeoCardContent.resolve(
    title: data['title'] as String? ?? page?.title ?? '',
    description: data['description'] as String? ?? page?.description,
    siteName: data['siteName'] as String? ?? page?.siteName ?? '',
    card: page?.card ?? DVSeoCardPage.appDefaults,
    logo: bytes(data['logo']),
    screenshot: bytes(data['screenshot']),
  );
  final OverlayEntry entry = OverlayEntry(
    builder: (BuildContext context) => Positioned(
      left: 0,
      top: 0,
      width: 1200,
      height: 630,
      child: DVSeoCardView(content: content),
    ),
  );
  _cardEntry = entry;
  overlay.insert(entry);
  final BuildContext context = overlay.context;
  unawaited(() async {
    await dvPrecacheSeoCard(context, content)
        .timeout(const Duration(seconds: 6), onTimeout: () {});
    if (!identical(_cardEntry, entry)) return;
    entry.markNeedsBuild();
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (identical(_cardEntry, entry)) dvSeoCardReady = true;
  }());
}

/// Takes the card down.
void dvSeoCardHide() {
  dvSeoCardReady = false;
  _cardEntry?.remove();
  _cardEntry = null;
}
