import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:material_ui/material_ui.dart';

/// The mode `DV.Theme.setMode` chose, which [DVThemeModeFrame] draws.
///
/// A static field on `DVTheme` held it before, and no widget depended on it:
/// the generated root reads `themeMode: .system` once, so a new mode reached
/// the screen only when something rebuilt the whole application.
final ValueNotifier<ThemeMode> _mode = ValueNotifier<ThemeMode>(.system);

ValueListenable<ThemeMode> get dvThemeModeListenable => _mode;

ThemeMode get dvThemeMode => _mode.value;

void dvSetThemeMode(ThemeMode mode) => _mode.value = mode;

/// The application as `DV.Theme.mode` says: light, dark, or the device's own.
///
/// `DV.run` puts this above the application's root. A chosen mode is the
/// brightness the application is told the platform has, in the `MediaQuery`
/// every widget below reads, which is how a `MaterialApp` on
/// `themeMode: .system` -- the generated root, and an `@DVAppRoot` that
/// passes `parts.themeMode` -- picks its theme or dark theme. So the root is
/// never rebuilt: the router, the route and every page's state stay as they
/// were, and the switch is the `MaterialApp`'s own theme animation, not a
/// reload. Everything else that follows the platform's scheme (the splash,
/// Studio, the docs style) follows the chosen mode with it.
///
/// The tree has the same shape in every mode, so switching to or from
/// `system` does not remount the application.
class DVThemeModeFrame extends StatelessWidget {
  const DVThemeModeFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: _mode,
    child: child,
    builder: (BuildContext context, ThemeMode mode, Widget? child) {
      final MediaQueryData? media = MediaQuery.maybeOf(context);
      if (media == null) return child!;
      return MediaQuery(
        data: media.copyWith(
          platformBrightness: switch (mode) {
            .light => .light,
            .dark => .dark,
            .system => media.platformBrightness,
          },
        ),
        child: child!,
      );
    },
  );
}
