/// The document a signed-in reader is sent for a guarded route the build
/// could not capture signed in.
///
/// The build captures each guarded route with a stand-in session
/// (dartvel_cli's guarded_capture.dart). A route it still could not capture
/// -- a guard that refuses the stand-in, a page whose data calls went
/// unanswered -- used to be served as its title over string literals scraped
/// from its source (`canCreate`, `]}`, `studioUrl` as paragraphs), with no
/// links and no navigation. This is what it gets instead, from the static
/// build and the web server alike: the signed-in pages as links in a named
/// navigation landmark, the route's declared title as its heading and its
/// declared description, in the app's shell and theme. Nothing in it comes
/// from source text, and nothing in it belongs to anybody.
library;

import 'dart:convert';

/// The pages a signed-in reader's navigation lists: every guarded route at
/// the top of the route table (one segment, no parameter), in route order,
/// named by its declared title or, with none, by its path.
Map<String, String> dvSignedInNavigation({
  required Iterable<String> guarded,
  required Map<String, String> titles,
}) =>
    <String, String>{
      for (final String route in guarded)
        if (RegExp(r'^/[^/:*]+$').hasMatch(route))
          route: (titles[route]?.trim().isNotEmpty ?? false) ? titles[route]!.trim() : _named(route),
    };

String _named(String route) {
  final String words = route.substring(1).replaceAll(RegExp(r'[-_]+'), ' ').trim();
  return words.isEmpty ? route : '${words[0].toUpperCase()}${words.substring(1)}';
}

/// [route]'s shell document: [navigation] (path to name) as links, the one
/// for [route] marked as the current page, then [title] as the heading and
/// [description] under it.
String dvGuardedShellDocument({
  required String route,
  required String title,
  String? description,
  required Map<String, String> navigation,
}) {
  const HtmlEscape text = HtmlEscape(HtmlEscapeMode.element);
  const HtmlEscape attribute = HtmlEscape(HtmlEscapeMode.attribute);
  final StringBuffer out = StringBuffer();
  if (navigation.isNotEmpty) {
    out.write('<header><nav aria-label="Pages">');
    navigation.forEach((String path, String name) {
      out.write('<a href="${attribute.convert(path)}"'
          '${path == route ? ' aria-current="page"' : ''}>${text.convert(name)}</a>');
    });
    out.write('</nav></header>\n');
  }
  out.write('<main><h1>${text.convert(title)}</h1>');
  final String? said = description?.trim();
  if (said != null && said.isNotEmpty) out.write('<p>${text.convert(said)}</p>');
  out.write('</main>');
  return out.toString();
}
