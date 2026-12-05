import 'package:material_ui/material_ui.dart';

/// The default application theme, shared by new projects and standalone Studio.
ThemeData dartvelDefaultTheme(
  Brightness brightness, {
  String? fontPackage = 'dartvel_flutter',
}) {
  final dark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    // The site's face, everywhere except code. Without it every page
    // renders in Roboto, which is Flutter's default and reads as nobody
    // having made a decision. Set on the theme rather than on each widget
    // so a page that styles nothing still gets it.
    //
    // Named by its asset path rather than with `package:`. A theme's package
    // is inherited by every TextStyle merged into it, so a widget that names
    // an installed font (`DV.Platform.fonts`) asked for
    // "packages/dartvel_flutter/<that font>", which does not exist, and was
    // drawn in Manrope instead.
    fontFamily: fontPackage == null ? 'Manrope' : 'packages/$fontPackage/Manrope',
    scaffoldBackgroundColor: dark
        ? const Color(0xFF0A0D13)
        : const Color(0xFFFFFFFF),
    colorScheme: ColorScheme.fromSeed(
      // Seeded from the site's own accent, so Material's generated roles
      // land in the same family as the palette the pages actually use.
      // It used to be seeded from a blue nobody picked, which is where
      // every cool grey on the site came from.
      seedColor: const Color(0xFF2F6BFF),
      brightness: brightness,
    ),
    // Always drawn, never faded. thumbVisibility keeps the thumb on screen
    // after the scroll stops; trackVisibility keeps the groove behind it, so
    // the thumb reads as a position in a whole rather than a mark floating at
    // the edge of the page.
    scrollbarTheme: ScrollbarThemeData(
      thumbVisibility: WidgetStateProperty.all(true),
      trackVisibility: WidgetStateProperty.all(true),
      // Draggable on every platform. Flutter resolves this as
      // `interactive ?? theme.interactive ?? !_useAndroidScrollbar`, and a
      // phone browser reports Android, so without it the thumb was drawn and
      // ignored every touch -- a visible control that does nothing, which
      // reads as a broken page rather than a missing feature.
      interactive: true,
      // Wider while a finger holds it. Ten points is a comfortable mark for a
      // pointer and a thin target for a thumb.
      thickness: WidgetStateProperty.resolveWith(
        (Set<WidgetState> states) =>
            states.contains(WidgetState.dragged) ? 14 : 10,
      ),
      radius: const Radius.circular(6),
      // Quiet against both grounds. A scrollbar that is permanently visible is
      // permanently in the corner of somebody's eye, so it is drawn at the
      // weight of a rule rather than of a control.
      thumbColor: WidgetStateProperty.all(
        dark ? const Color(0xFF39435A) : const Color(0xFFC2C9D8),
      ),
      trackColor: WidgetStateProperty.all(
        dark ? const Color(0xFF161B25) : const Color(0xFFF1F3F8),
      ),
      trackBorderColor: WidgetStateProperty.all(
        dark ? const Color(0xFF222A38) : const Color(0xFFE3E7EF),
      ),
    ),
  );
}

/// [theme] with every page's scrollbar always on screen.
///
/// The always-visible defaults used to live only in [dartvelDefaultTheme], so
/// an application that brought its own theme got Flutter's: a thumb that
/// shows while scrolling and fades away. Visibility and dragging are forced;
/// the application's own thickness, radius and colours are kept, and
/// Dartvel's quiet ones fill whatever it did not set.
ThemeData dvWithPageScrollbars(ThemeData theme) {
  final ScrollbarThemeData own = theme.scrollbarTheme;
  final ScrollbarThemeData fallback = dartvelDefaultTheme(theme.brightness, fontPackage: null).scrollbarTheme;
  return theme.copyWith(
    scrollbarTheme: own.copyWith(
      thumbVisibility: WidgetStateProperty.all(true),
      trackVisibility: WidgetStateProperty.all(true),
      interactive: true,
      thickness: own.thickness ?? fallback.thickness,
      radius: own.radius ?? fallback.radius,
      thumbColor: own.thumbColor ?? fallback.thumbColor,
      trackColor: own.trackColor ?? fallback.trackColor,
      trackBorderColor: own.trackBorderColor ?? fallback.trackBorderColor,
    ),
  );
}

/// A project's own colours for one brightness, as `dartvel.theme.light` or
/// `dartvel.theme.dark` in `pubspec.yaml` declares them.
///
/// [background] is the page behind everything; [surface] anything raised above
/// it (cards, menus, a link's preview card, dialogs); [sunken] a band set into
/// a surface (a preview card's address band, a field); [text] and [muted] the
/// ink on those; [outline] rules and borders; [primary] and [onPrimary] the
/// brand colour and the ink on it. Every one is optional: what a project
/// leaves out keeps the base theme's.
final class const DVThemeColors({
  final Color? background,
  final Color? surface,
  final Color? sunken,
  final Color? text,
  final Color? muted,
  final Color? outline,
  final Color? primary,
  final Color? onPrimary,
});

/// [base] painted in a project's own [colors].
///
/// The generated app root uses it when `dartvel.theme` is declared, so every
/// surface the framework draws for the project -- its pages, a link's preview
/// card, menus, tooltips, Studio -- is in the project's colours rather than
/// the framework default. Without it a project that painted its pages from a
/// palette of its own left Flutter's theme at the default, and everything the
/// framework drew for it came up in someone else's colours.
///
/// Every raised container is the project's [DVThemeColors.surface] and the
/// highest one its [DVThemeColors.sunken], instead of Material's tints of a
/// seed the project never chose. The framework's other defaults (its font,
/// its always-visible scrollbars) are kept.
ThemeData dvProjectTheme(ThemeData base, DVThemeColors colors) {
  final Color? surface = colors.surface;
  final Color? text = colors.text;
  return base.copyWith(
    scaffoldBackgroundColor: colors.background,
    canvasColor: surface,
    cardColor: surface,
    dividerColor: colors.outline,
    colorScheme: base.colorScheme.copyWith(
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: colors.muted,
      outline: colors.outline,
      surfaceContainerLowest: surface,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: colors.sunken,
    ),
    textTheme: text == null
        ? null
        : base.textTheme.apply(bodyColor: text, displayColor: text),
    iconTheme: text == null ? null : base.iconTheme.copyWith(color: text),
  );
}
