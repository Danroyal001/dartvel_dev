/// What a module contributed to a captured page, marked so the server can
/// leave it out while the module is switched off.
///
/// A page is captured once, at build time, with every module on. A module
/// switched off in Studio takes its pages away (they answer 404) and, once
/// the app runs, its links and cards: `DV.Modules.watch` returns nothing of
/// it. Without this, the captured page still carried them -- the menu's
/// "Blog" link and the home page's card -- dead for a reader without scripts
/// and for a crawler, and gone the moment the app took the page over.
///
/// The capture marks each element that came from a module's contribution to
/// a slot with `data-dv-module="<id>"` (a link the module's
/// `DVModuleLink` named, a `DVModuleCard`, a `DVModuleRecordSection`), and the
/// SSR-first layout marks the painted pieces inside one the same way.
/// [dvRenderRoutePage], the one render function the static build and the
/// web-server share, drops every element a switched-off module marked
/// ([dvWithoutSwitchedOffModules]).
library;

import '../modules/modules.dart' show dvModuleRegistry;

/// The attribute a module's contribution carries in a captured page.
const String dvModuleMarkAttribute = 'data-dv-module';

/// Elements with no closing tag.
const Set<String> _void = <String>{
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta',
  'source', 'track', 'wbr',
};

final RegExp _marked = RegExp('<([A-Za-z][A-Za-z0-9-]*)\\b[^>]*\\s$dvModuleMarkAttribute="([^"]*)"[^>]*>');

/// [html] without each element, with everything inside it, whose
/// `data-dv-module` names a module [isOff] says is off. [html] itself when
/// nothing is left out.
String dvWithoutModules(String html, bool Function(String id) isOff) {
  if (!html.contains(dvModuleMarkAttribute)) return html;
  final StringBuffer out = StringBuffer();
  int cursor = 0;
  bool changed = false;
  while (true) {
    final RegExpMatch? match = _marked.allMatches(html, cursor).firstOrNull;
    if (match == null) break;
    final int start = match.start;
    final int tagEnd = match.end;
    if (!isOff(match.group(2)!)) {
      out.write(html.substring(cursor, tagEnd));
      cursor = tagEnd;
      continue;
    }
    out.write(html.substring(cursor, start));
    cursor = _elementEnd(html, match.group(1)!.toLowerCase(), tagEnd, selfClosing: match.group(0)!.endsWith('/>'));
    changed = true;
  }
  if (!changed) return html;
  out.write(html.substring(cursor));
  return out.toString();
}

/// Where the element named [name], whose opening tag ends at [from], ends.
int _elementEnd(String html, String name, int from, {required bool selfClosing}) {
  if (selfClosing || _void.contains(name)) return from;
  final RegExp tags = RegExp('<(/?)$name\\b[^>]*>', caseSensitive: false);
  int depth = 1;
  for (final RegExpMatch tag in tags.allMatches(html, from)) {
    if (tag.group(1) == '/') {
      depth--;
      if (depth == 0) return tag.end;
    } else if (!tag.group(0)!.endsWith('/>')) {
      depth++;
    }
  }
  // Never closed: the rest of the document was inside it.
  return html.length;
}

/// [html] without what each switched-off module contributed: a module this
/// process registered and that is off, for the tenant the work is for. A
/// module the process never registered (the static build, which has none)
/// is not taken for off.
String dvWithoutSwitchedOffModules(String html) => dvWithoutModules(
      html,
      (String id) => dvModuleRegistry.maybeGet(id) != null && !dvModuleRegistry.isEnabled(id),
    );

/// The ids of the modules this process registered that are off for the
/// tenant the work is for, sorted.
List<String> dvSwitchedOffModuleIds() => <String>[
      for (final String id in dvModuleRegistry.ids)
        if (!dvModuleRegistry.isEnabled(id)) id,
    ]..sort();

final RegExp _htmlTag = RegExp('<html(?=[\\s>])', caseSensitive: false);

/// [document] with its `<html>` tag saying which modules are off
/// (`data-dv-off="blog gallery"`): the SSR-first stylesheet moves what
/// follows a switched-off module's card to where the app draws it then
/// (`html[data-dv-off~=blog]`). [document] itself when [off] is empty.
String dvWithOffModulesMarked(String document, List<String> off) {
  if (off.isEmpty) return document;
  final RegExpMatch? tag = _htmlTag.firstMatch(document);
  if (tag == null) return document;
  return '${document.substring(0, tag.end)} data-dv-off="${off.join(' ')}"${document.substring(tag.end)}';
}
