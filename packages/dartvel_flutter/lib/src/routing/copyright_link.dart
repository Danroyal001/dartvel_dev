/// The footer's copyright line as a real link.
///
/// "© <year> <holder>", drawn as a [DVNavLink]: an `<a>` in the
/// server-rendered page that a keyboard reaches and a screen reader names,
/// with a tooltip. Its holder, address and name come from `dartvel.copyright`
/// in pubspec.yaml, which the build turns into `DartvelConfig.copyrightHolder`,
/// `copyrightUrl` and `copyrightLabel`:
///
/// ```dart
/// DVCopyrightLink(
///   holder: DartvelConfig.copyrightHolder,
///   url: DartvelConfig.copyrightUrl,
///   label: DartvelConfig.copyrightLabel,
/// )
/// ```
///
/// A web address opens in this tab, like a page of the app: the line is the
/// site's own credit, not a link out to somebody else.
library dartvel_flutter.routing.copyright_link;

import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart' show DVModifier, DVRouteTarget, DVText;
import 'link_interception.dart' show DVLinkTarget;
import 'nav_link.dart' show DVLinkPreview, DVNavLink;

class DVCopyrightLink extends StatelessWidget {
  const DVCopyrightLink({
    super.key,
    required this.holder,
    required this.url,
    this.label,
    this.style,
  });

  /// Who holds the copyright.
  final String holder;

  /// A web address (`https://...`) or a page of the app (`/...`).
  final String url;

  /// The link's name and tooltip. Null: the words it shows.
  final String? label;

  /// How the words look. Null: the theme's small print.
  final DVModifier? style;

  @override
  Widget build(BuildContext context) {
    final String words = '© ${DateTime.now().year} $holder';
    final String name = label ?? words;
    final DVText text = DVText(words).modifier((style ?? const DVModifier().fontSize(13)).tooltip(name));
    if (url.startsWith('/')) {
      return DVNavLink(to: DVRouteTarget(url), semanticLabel: label, child: text);
    }
    return DVNavLink.external(
      url,
      target: DVLinkTarget.sameTab,
      preview: DVLinkPreview.none,
      semanticLabel: label,
      child: text,
    );
  }
}
