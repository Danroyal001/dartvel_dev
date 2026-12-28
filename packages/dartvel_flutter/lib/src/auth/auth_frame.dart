import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'auth_image_source.dart';

/// Which prebuilt account page a frame is drawn for.
enum DVAuthScreen { signIn, signUp, secondFactor, account }

/// Draws a whole account screen around the framework's [form]: the app's own
/// layout, art and copy, with the sign-in logic left to the framework.
typedef DVAuthFrameBuilder = Widget Function(
  BuildContext context,
  DVAuthScreen screen,
  Widget form,
);

/// Identity for prebuilt auth pages, generated from what the app already
/// declares: `dartvel.pwa` (short name, icon, theme colour, description), the
/// pubspec `description`, and `dartvel.auth` (tagline, hero image, panel
/// colour). Nothing here has to be written by hand for the pages to look like
/// the app.
///
/// Two hooks replace parts of the default screen:
/// [brandPanelBuilder] draws the brand side (beside the form on a wide
/// window), and [frameBuilder] draws the whole screen around the form.
/// [signInTitle] and [signUpTitle] name the pages in the app's own words.
class const DVAuthAppearance({
  /// The app's name as people know it (`dartvel.pwa.shortName`).
  final String name = '',

  /// One line about the app (`dartvel.auth.tagline`); empty shows none.
  final String tagline = '',

  /// A sentence or two about the app (`dartvel.pwa.description` or the
  /// pubspec `description`).
  final String? description,
  final String? icon,
  final String? heroImage,
  final Color? brandPanelColor,
  final WidgetBuilder? brandPanelBuilder,
  final DVAuthFrameBuilder? frameBuilder,
  final String? signInTitle,
  final String? signUpTitle,
}) {
  /// The heading an account page shows: named after the app when it has a
  /// name, the plain wording when it has none.
  String titleFor(DVAuthScreen screen) => switch (screen) {
    DVAuthScreen.signIn =>
      signInTitle ??
          (name.isEmpty ? 'Sign in to your account' : 'Sign in to $name'),
    DVAuthScreen.signUp =>
      signUpTitle ??
          (name.isEmpty ? 'Create an account' : 'Create your $name account'),
    DVAuthScreen.secondFactor => 'Verify your identity',
    DVAuthScreen.account => name.isEmpty ? 'Your account' : name,
  };
}

/// Shared, theme-derived layout for sign-in, sign-up and account pages.
///
/// At 720 logical pixels and wider it is a split hero: the brand side fills
/// the window's height in the app's colour, with its logo, name, tagline,
/// description and hero image, and the form sits on the page colour beside
/// it. Narrower, the brand is a band across the top and the form follows.
class const DVAuthFrame({
  super.key,
  required final DVAuthAppearance appearance,
  required final List<Widget> children,
  final DVAuthScreen screen = DVAuthScreen.account,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final DVAuthFrameBuilder? custom = appearance.frameBuilder;
    if (custom != null) {
      return custom(
        context,
        screen,
        Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i != children.length - 1) const SizedBox(height: 16),
            ],
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final _DVAuthBrand brand = _DVAuthBrand.of(context, appearance);
        final bool wide = box.maxWidth >= 720;
        final Widget form = Column(
          crossAxisAlignment: .stretch,
          mainAxisSize: .min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i != children.length - 1) const SizedBox(height: 16),
            ],
          ],
        );
        final double height = box.hasBoundedHeight
            ? box.maxHeight
            : MediaQuery.sizeOf(context).height
                  .clamp(640, double.infinity)
                  .toDouble();
        final Color page = Theme.of(context).scaffoldBackgroundColor;
        if (wide) {
          // Side by side, each side scrolling on its own when the window is
          // shorter than it: the brand stays put while the form moves.
          return Material(
            // The page the app's other screens sit on, not the card colour.
            color: page,
            child: SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: .stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: _panel(context, brand, box.maxWidth),
                  ),
                  Expanded(
                    flex: 6,
                    child: LayoutBuilder(
                      builder: (context, side) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: side.maxHeight,
                          ),
                          child: Center(
                            child: Padding(
                              padding: const .symmetric(
                                horizontal: 48,
                                vertical: 64,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 400,
                                ),
                                child: form,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Material(
          color: page,
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: box.hasBoundedHeight ? box.maxHeight : 0,
              ),
              child: Column(
                crossAxisAlignment: .stretch,
                children: [
                  _header(context, brand, box.maxWidth),
                  Padding(
                    padding: box.maxWidth <= 340
                        ? const .fromLTRB(16, 24, 16, 32)
                        : const .fromLTRB(24, 32, 24, 48),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: form,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// The brand side of a wide window. A panel the application drew owns its
  /// whole box: wrapping it in the default one drew a box inside a box.
  Widget _panel(BuildContext context, _DVAuthBrand brand, double width) {
    final Widget? custom = appearance.brandPanelBuilder?.call(context);
    if (custom != null) {
      return KeyedSubtree(
        key: const ValueKey('dv-auth-brand-panel'),
        child: custom,
      );
    }
    final TextTheme text = Theme.of(context).textTheme;
    final bool roomy = width >= 1200;
    final String headline = brand.headline;
    final String? body = brand.body;
    return KeyedSubtree(
      key: const ValueKey('dv-auth-brand-panel'),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: brand.gradient),
        child: Stack(
          fit: .expand,
          children: [
            Positioned.fill(child: _DVAuthBrandArt(color: brand.onColor)),
            LayoutBuilder(
              builder: (context, side) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: side.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: roomy ? const .all(64) : const .all(48),
                      child: Column(
                        crossAxisAlignment: .start,
                        children: [
                          _brandRow(
                            brand,
                            text.titleLarge,
                            logo: 48,
                            showName: headline != appearance.name,
                          ),
                          const Spacer(),
                          const SizedBox(height: 48),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Text(
                              headline,
                              style:
                                  (roomy
                                          ? text.displaySmall
                                          : text.headlineLarge)
                                      ?.copyWith(
                                        color: brand.onColor,
                                        fontWeight: .w600,
                                        height: 1.15,
                                      ),
                            ),
                          ),
                          if (body != null) ...[
                            const SizedBox(height: 16),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 480),
                              child: Text(
                                body,
                                style: text.bodyLarge?.copyWith(
                                  color: brand.onColor.withValues(alpha: 0.86),
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                          if (appearance.heroImage case final image?) ...[
                            const SizedBox(height: 32),
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxHeight: 280,
                                maxWidth: 520,
                              ),
                              child: ClipRRect(
                                borderRadius: const .all(.circular(16)),
                                child: _authImage(image, fit: .cover),
                              ),
                            ),
                          ],
                          const SizedBox(height: 48),
                          const Spacer(flex: 2),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The brand on a phone: a band across the top, in the app's colour.
  Widget _header(BuildContext context, _DVAuthBrand brand, double width) {
    final TextTheme text = Theme.of(context).textTheme;
    final double side = width <= 340 ? 16 : 24;
    final String? line = appearance.tagline.isNotEmpty
        ? appearance.tagline
        : appearance.description;
    return KeyedSubtree(
      key: const ValueKey('dv-auth-brand-header'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: brand.gradient,
          borderRadius: const .vertical(bottom: .circular(24)),
        ),
        child: ClipRRect(
          borderRadius: const .vertical(bottom: .circular(24)),
          child: Stack(
            children: [
              Positioned.fill(child: _DVAuthBrandArt(color: brand.onColor)),
              Padding(
                padding: .fromLTRB(side, 32, side, 32),
                child: Column(
                  crossAxisAlignment: .start,
                  mainAxisSize: .min,
                  children: [
                    _brandRow(brand, text.titleLarge, logo: 44, showName: true),
                    if (line != null && line.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        line,
                        style:
                            (appearance.tagline.isNotEmpty
                                    ? text.headlineSmall
                                    : text.bodyLarge)
                                ?.copyWith(
                                  color: brand.onColor,
                                  fontWeight: appearance.tagline.isNotEmpty
                                      ? .w600
                                      : null,
                                  height: 1.3,
                                ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _brandRow(
    _DVAuthBrand brand,
    TextStyle? style, {
    required double logo,
    required bool showName,
  }) {
    final bool hasLogo = appearance.icon != null || appearance.name.isNotEmpty;
    return Row(
      children: [
        if (hasLogo)
          _DVAuthLogo(appearance: appearance, size: logo, color: brand.onColor),
        if (hasLogo && showName && appearance.name.isNotEmpty)
          const SizedBox(width: 12),
        if (showName && appearance.name.isNotEmpty)
          Flexible(
            child: Text(
              appearance.name,
              style: style?.copyWith(color: brand.onColor, fontWeight: .w600),
            ),
          ),
      ],
    );
  }
}

/// The colours and words the default frame draws the brand with.
class const _DVAuthBrand({
  required final Color color,
  required final Color onColor,
  required final String headline,
  required final String? body,
}) {
  static _DVAuthBrand of(BuildContext context, DVAuthAppearance appearance) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;
    final Color? declared = appearance.brandPanelColor;
    final Color color =
        declared ?? (dark ? scheme.primaryContainer : scheme.primary);
    final Color onColor = declared == null
        ? (dark ? scheme.onPrimaryContainer : scheme.onPrimary)
        : ThemeData.estimateBrightnessForColor(declared) == Brightness.dark
        ? Colors.white
        : const Color(0xFF111111);
    final String? description =
        appearance.description == null || appearance.description!.trim().isEmpty
        ? null
        : appearance.description;
    // The biggest words are the tagline; with none, the description; with
    // neither, the name itself. Never words the app did not write.
    final String headline = appearance.tagline.isNotEmpty
        ? appearance.tagline
        : description ?? appearance.name;
    final String? body = appearance.tagline.isNotEmpty ? description : null;
    return _DVAuthBrand(
      color: color,
      onColor: onColor,
      headline: headline,
      body: body,
    );
  }

  /// The colour, a shade deeper towards the bottom corner.
  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [color, Color.lerp(color, Colors.black, 0.22)!],
  );
}

/// The app's icon, or a monogram of its name when it has none (or the file
/// is missing): the logo place is never empty.
class const _DVAuthLogo({
  required final DVAuthAppearance appearance,
  required final double size,
  required final Color color,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final Widget monogram = DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: .all(.circular(size * 0.26)),
        border: .all(color: color.withValues(alpha: 0.28)),
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Text(
            dvAuthMonogram(appearance.name),
            style: TextStyle(
              color: color,
              fontSize: size * 0.4,
              fontWeight: .w700,
              height: 1,
            ),
          ),
        ),
      ),
    );
    final String? icon = appearance.icon;
    return ExcludeSemantics(
      // The name is written beside it; a reader hears it once.
      child: KeyedSubtree(
        key: const ValueKey('dv-auth-logo'),
        child: icon == null
            ? monogram
            : ClipRRect(
                borderRadius: .all(.circular(size * 0.26)),
                child: _authImage(
                  icon,
                  width: size,
                  height: size,
                  fit: .contain,
                  missing: monogram,
                ),
              ),
      ),
    );
  }
}

/// One or two initials of [name]: `Eating Today` and `EatingToday` are `ET`.
String dvAuthMonogram(String name) {
  final List<String> words = name
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (Match m) => '${m[1]} ${m[2]}',
      )
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((String word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return '';
  return words.take(2).map((String word) => word[0].toUpperCase()).join();
}

/// Soft shapes in the brand colour, so the panel is not a flat block. Drawn,
/// not an image: every app gets it with nothing to supply.
class const _DVAuthBrandArt({required final Color color})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: const ValueKey('dv-auth-brand-art'),
    // A CustomPaint draws past its own box: unclipped, the panel's big
    // circle was painted across the form side.
    child: ClipRect(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(painter: _DVAuthBrandArtPainter(color)),
          ),
        ),
      ),
    ),
  );
}

class _DVAuthBrandArtPainter extends CustomPainter {
  _DVAuthBrandArtPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = size.shortestSide;
    canvas.drawCircle(
      Offset(size.width * 1.02, size.height * 0.02),
      unit * 0.62,
      Paint()..color = color.withValues(alpha: 0.07),
    );
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.12),
      unit * 0.30,
      Paint()
        ..color = color.withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      Offset(size.width * -0.08, size.height * 1.04),
      unit * 0.48,
      Paint()..color = color.withValues(alpha: 0.05),
    );
  }

  @override
  bool shouldRepaint(_DVAuthBrandArtPainter old) => old.color != color;
}

/// An auth page image from the asset bundle, or from the site for a file in
/// the project's web/ folder; a missing one shows [missing], or nothing.
Widget _authImage(
  String path, {
  double? width,
  double? height,
  BoxFit? fit,
  Widget? missing,
}) {
  final DVAuthImageSource source = dvAuthImageSource(path, web: kIsWeb);
  Widget fallback(BuildContext context, Object error, StackTrace? stack) =>
      missing ?? const SizedBox.shrink();
  return source.network
      ? Image.network(
          source.location,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: fallback,
        )
      : Image.asset(
          source.location,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: fallback,
        );
}
