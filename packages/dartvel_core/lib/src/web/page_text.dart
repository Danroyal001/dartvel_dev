/// The text a page contains, taken from its source.
///
/// A Flutter web app has an empty body until JavaScript runs, so a crawler, a
/// link preview and a reader with scripting turned off all see nothing.
/// `dartvel prerender` can fix that, but it drives a real browser, and
/// `dartvel build web` does not run one — so pages shipped blank.
///
/// The generator already reads the page, and the text is in the source:
/// `DVText('...')` and `Text('...')` literals, in the order they are written.
/// That is not everything a rendered page says, and it is most of it, for the
/// cost of a regular expression rather than a browser.
library;

import 'dart:convert';

import 'document_slots.dart' show dvBodyEndInsertionPoint;
import 'document_fields.dart' show dvRevealNoscriptCss, dvTrapCss;
import 'find_in_page.dart';
import 'ssr_first.dart' show dvIsSsrFirst;

/// Every string literal in the source.
///
/// Not "the first argument of DVText or Text": matching framework widget
/// names is hardcoding one level down, and real pages wrap their text in
/// their own components -- Heading, Body, Eyebrow, a code block holding a
/// list of strings. A generator that knows only the framework's names finds
/// nothing on them, which is what the site's own pages returned.
///
/// So: take every literal and decide by what it looks like, not by what
/// enclosed it.
final RegExp _literal = RegExp(r'''(?:'([^'\\\n]*)'|"([^"\\\n]*)")''');

/// Lines that are code rather than content.
///
/// An import or a library directive, whose URI is a string literal nobody
/// should read on the page. And an annotation: `@pragma('vm:entry-point')`
/// put "vm:entry-point" at the top of every page, and `@DVPage(title: ...)`
/// repeated the title inside the body it already titles.
final RegExp _directive =
    RegExp(r'^\s*(?:@|import\b|export\b|part\b|library\b)', multiLine: true);

/// Strings that are on the page as data rather than as prose.
bool _isProse(String value) {
  final text = value.trim();
  if (text.isEmpty) return false;
  // A route, an asset, a colour, a key: present in the source, meaningless in
  // a paragraph, and actively misleading in a search result.
  if (text.startsWith('/') || text.startsWith('#')) return false;
  if (RegExp(r'^[\w./-]+\.(png|jpg|svg|webp|json|dart|css|js)$')
      .hasMatch(text)) {
    return false;
  }
  // A single token with no spaces that looks like an identifier rather than a
  // word — snake_case, a path fragment, a hex value.
  if (!text.contains(' ') && RegExp(r'[_/\\]|^[0-9A-Fa-f]{6}$').hasMatch(text)) {
    return false;
  }
  return true;
}

/// The prose in [source], in order, without repeats.
///
/// Interpolated strings are skipped. `'Loaded at: $when'` in a body is worse
/// than nothing: it is visibly broken text on a page a crawler is reading.
List<String> dvPageText(String source) {
  final found = <String>[];
  final seen = <String>{};

  // Directive lines removed first: a package URI is a string literal and is
  // not something anyone should read on the page.
  final body = source
      .split('\n')
      .where((String line) => !_directive.hasMatch(line))
      .join('\n');

  for (final RegExpMatch match in _literal.allMatches(body)) {
    final value = (match.group(1) ?? match.group(2) ?? '').trim();
    if (value.contains(r'$')) continue;
    if (!_isProse(value)) continue;
    if (seen.add(value)) found.add(value);
  }
  return found;
}

/// The fallback's own stylesheet, and the rules that print it.
///
/// The crawler-visible block is real semantic HTML -- headings, links, code
/// blocks -- and it shipped with none. Viewed with scripting off, or by
/// anything that does not run the app, every line ran the full width of the
/// window in the browser's default serif.
///
/// Every rule is scoped to `.dv-fallback`, so none of it reaches the running
/// application: a `max-width` on `body` would break every Dartvel app's own
/// layout, and nothing here sets one.
///
/// On the screen the block is a clipped box one pixel square: laid out, so
/// the browser's find searches it, and painting nothing, so the application
/// keeps the screen. It used to be `display:none`, which is the one kind of
/// hidden find skips, and is why Ctrl+F on a Dartvel page found nothing.
/// Each paragraph inside is `hidden="until-found"` besides (see
/// [dvFindableHtml]), which is what makes the browser say which one it
/// matched.
///
/// It is shown again in two places. A reader with scripting off gets it from
/// the `<noscript>` override, which is the one thing noscript is still needed
/// for. A printer gets it from the `@media print` rules, which also take away
/// what Flutter paints into: a canvas prints as one bitmap the width of the
/// window -- clipped, at screen resolution, with no text to select and no
/// page break anywhere sensible. Both turn the until-found paragraphs on as
/// well, and by `[data-dv-anchor]` rather than by the attribute's value: a
/// browser that does not know until-found reads it as plain `hidden`, and a
/// page that opted out of find keeps its paragraphs plainly hidden.
///
/// A reading column, a system font, and the reader's colour scheme. Nothing
/// decorative: this is the page someone sees when the app cannot run, and it
/// should look like a document rather than like a broken site.
const String dvFallbackCss =
    '.dv-fallback{max-width:44rem;margin:0 auto;padding:2rem 1.25rem;'
    'font:16px/1.65 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;'
    'color:#0b1020;background:#fff}'
    // A form's honeypot (document_fields.dart): never on the screen.
    '$dvTrapCss'
    '.dv-fallback h1{font-size:1.9rem;line-height:1.2;margin:0 0 1rem}'
    '.dv-fallback h2{font-size:1.35rem;line-height:1.25;margin:2rem 0 .75rem}'
    '.dv-fallback h3{font-size:1.1rem;margin:1.5rem 0 .5rem}'
    '.dv-fallback p{margin:0 0 1rem}'
    // A picture keeps its real width attribute (its space while it loads)
    // and still fits the column, at its own shape.
    '.dv-fallback img{max-width:100%;height:auto}'
    '.dv-fallback a{color:#2f6bff}'
    '.dv-fallback pre{overflow-x:auto;padding:1rem;border-radius:8px;'
    'background:#0b1020;color:#c0caf5}'
    '.dv-fallback code{font:13.5px/1.6 ui-monospace,Menlo,Consolas,monospace}'
    '@media (prefers-color-scheme:dark){'
    '.dv-fallback{color:#f2f5fa;background:#0a0d13}'
    '.dv-fallback a{color:#7ba2ff}}'
    // In the document, off the screen. The application is what the reader
    // came for; this is what the crawler, the printer, the browser's find
    // and a browser with no scripting get instead. Fixed, so a find that
    // scrolls to it moves nothing the reader can see.
    '@media screen{.dv-fallback{position:fixed;top:0;left:0;width:1px;'
    'height:1px;max-width:none;margin:0;padding:0;border:0;overflow:hidden;'
    'clip-path:inset(50%);white-space:normal;pointer-events:none}}'
    // What the printer is given. Flutter's own host elements go first: they
    // are what the page looks like and not what it says.
    '@media print{'
    'flutter-view,flt-glass-pane,flt-scene-host,flt-semantics-host,canvas'
    '{display:none!important}'
    '.dv-fallback{display:block!important;position:static!important;'
    'width:auto!important;height:auto!important;overflow:visible!important;'
    'clip-path:none!important;max-width:none;margin:0;padding:0;'
    'color:#000;background:#fff;font-size:11pt}'
    '.dv-fallback [data-dv-anchor]{display:block!important;'
    'content-visibility:visible!important}'
    '.dv-fallback a{color:#000;text-decoration:underline}'
    // Nobody clicks a printed link, so it has to say where it went.
    '.dv-fallback a[href]::after{content:" (" attr(href) ")";font-size:.85em}'
    '.dv-fallback pre{background:#fff;color:#000;border:1px solid #999;'
    'white-space:pre-wrap}'
    '.dv-fallback h1,.dv-fallback h2,.dv-fallback h3{break-after:avoid}'
    '@page{margin:18mm}'
    '}';

/// What turns the block back on for a reader whose browser will never run the
/// app: the reading column instead of the clipped box, and every paragraph
/// shown.
const String dvFallbackNoscriptCss =
    '.dv-fallback{position:static;width:auto;height:auto;max-width:44rem;'
    'margin:0 auto;padding:2rem 1.25rem;overflow:visible;clip-path:none;'
    'pointer-events:auto}'
    // The page around the reading column takes the column's colours, edge to
    // edge: the column alone painted a dark strip on the browser's white page,
    // under its default 8px body margin (owner, 20 Nov 2026, on dartvel.dev).
    'html,body{margin:0;background:#fff}'
    '@media (prefers-color-scheme:dark){html,body{background:#0a0d13}}'
    '.dv-fallback [data-dv-anchor]{display:block;content-visibility:visible}'
    // A form in the column (contact, search): fields and buttons in the
    // column's colours rather than the browser's grey boxes. `:where` keeps
    // them below any rule of the column's own (the honeypot, a password's
    // eye) and below the app's look the build captured (the shell's theme).
    ':where(.dv-fallback) :is(input:not([type=hidden]):not([type=checkbox]):not([type=radio])'
    ':not([type=submit]):not([type=button]),textarea,select)'
    '{display:block;width:100%;box-sizing:border-box;margin:4px 0 12px;padding:10px 12px;'
    'font:inherit;color:inherit;background:#fff;border:1px solid #c5cbd6;border-radius:8px}'
    ':where(.dv-fallback) :is(button,[role=button],input[type=submit],input[type=button])'
    '{display:inline-block;padding:10px 18px;font:inherit;font-weight:600;color:#fff;'
    'background:#2f6bff;border:0;border-radius:8px;cursor:pointer}'
    '@media (prefers-color-scheme:dark){'
    ':where(.dv-fallback) :is(input:not([type=hidden]):not([type=checkbox]):not([type=radio])'
    ':not([type=submit]):not([type=button]),textarea,select)'
    '{background:#131823;border-color:#3a4252}'
    ':where(.dv-fallback) :is(button,[role=button],input[type=submit],input[type=button])'
    '{color:#0a0d13;background:#7ba2ff}}'
    // A password's eye flips the field with script; with none it could only
    // be a button that does nothing.
    '$dvRevealNoscriptCss'
    '$dvTrapCss';

/// Both style elements the block is written with.
const String dvFallbackStyle =
    '<style class="dv-fallback-style">$dvFallbackCss</style>'
    // The reader whose browser will never run the app. A style element here
    // rather than the content itself: the content is in the document now, and
    // this only turns it back on.
    '<noscript class="dv-fallback-style">'
    '<style>$dvFallbackNoscriptCss</style></noscript>';

/// Records how far the reader has scrolled the server-rendered document, in
/// `window.__dvScrollY`, until the app is in.
///
/// The engine fixes the body in place when it starts, which puts the
/// document back at the top, so the app could never ask the window where the
/// reader was. The page shell reads this once and opens the page there.
/// Recording stops once the engine's view is in the document: its own reset
/// to the top is not the reader.
const String dvTakeoverScrollScript =
    '<script>(function(){var w=window,d=document;function r(){'
    'if(!d.querySelector("flutter-view,flt-glass-pane"))w.__dvScrollY=w.scrollY}'
    'r();w.addEventListener("scroll",r,{passive:true})})()</script>';

/// Whether the block a page was served with is no longer the page on screen.
///
/// The application routes on the client, so one navigation later the block in
/// the document describes the page the reader arrived on. Printing that is a
/// worse answer than printing nothing, and it is the kind that looks right:
/// the right title in the tab, somebody else's page on the paper. [stamped]
/// is what the build wrote on the block, [current] is where the reader is.
///
/// Nothing stamped means nothing to compare, and a block dropped on a guess
/// is a page that stops printing for no reason.
bool dvFallbackIsStale(String? stamped, String current) {
  if (stamped == null || stamped.isEmpty) return false;
  String trim(String path) {
    final String trimmed = path.replaceAll(RegExp(r'/+$'), '');
    return trimmed.isEmpty ? '/' : trimmed;
  }

  return trim(stamped) != trim(current);
}

/// The block's opening tag, carrying the path it was written for.
String _openFallback(String? path) {
  if (path == null || path.isEmpty) return '<div class="dv-fallback">';
  const escape = HtmlEscape(HtmlEscapeMode.attribute);
  return '<div class="dv-fallback" data-dv-path="${escape.convert(path)}">';
}

/// Where the block goes in [html]: at the end of the body, or first in it
/// when the shell is SSR-first (see `dvSsrFirstHead`), so the document is
/// parsed -- and painted -- before the splash ever is.
int _insertionPoint(String html) {
  if (dvIsSsrFirst(html)) {
    final Match? body = RegExp(r'<body\b[^>]*>').firstMatch(html);
    if (body != null) return body.end;
  }
  return dvBodyEndInsertionPoint(html);
}

/// Markers, so a rebuild replaces the block rather than adding another.
const String _open = '<!-- dartvel:text -->';
const String _close = '<!-- /dartvel:text -->';

/// Put [lines] into [html] as the page's own document.
///
/// In the document rather than inside `<noscript>`: a browser that is running
/// the app does not parse noscript content into the page at all, so nothing
/// there can be styled, read by a screen reader or printed. It is hidden from
/// the screen by [dvFallbackStyle], shown again for a reader with scripting
/// off, and shown again for a printer -- which is the only copy of the page
/// worth printing, since the app itself is a canvas.
String dvApplyPageText(String html, List<String> lines, {String? path}) {
  final cleaned =
      html.replaceAll(RegExp('$_open.*?$_close\n?', dotAll: true), '');
  if (lines.isEmpty) return cleaned;

  final at = _insertionPoint(cleaned);
  // No body to put it in. Unchanged beats inventing structure around
  // someone's template.
  if (at < 0) return cleaned;

  const escape = HtmlEscape(HtmlEscapeMode.element);
  // The first line is the page's own heading; a document with no h1 reads as
  // a fragment to a crawler.
  final StringBuffer content = StringBuffer()
    ..writeln('<h1>${escape.convert(lines.first)}</h1>');
  for (final String line in lines.skip(1)) {
    content.writeln('<p>${escape.convert(line)}</p>');
  }
  final buffer = StringBuffer()
    ..writeln(_open)
    ..writeln(dvFallbackStyle)
    ..writeln(dvTakeoverScrollScript)
    ..writeln(_openFallback(path))
    // Each paragraph in a section the browser's find searches.
    ..write(dvFindableHtml(content.toString()))
    ..writeln('</div>')
    ..writeln(_close);

  return '${cleaned.substring(0, at)}$buffer${cleaned.substring(at)}';
}

/// Put ready-made semantic HTML into the crawler-visible region.
///
/// [dvApplyPageText] escapes what it is given, because it is given plain
/// strings pulled out of the page source. The semantics tree produces markup
/// — headings, anchors, landmarks — and passing that through the same path
/// would ship `&lt;h2&gt;` on every page, which is worse than the paragraphs
/// it replaces.
///
/// Both write into the same marked region, so calling this after the text
/// extractor replaces its output rather than appending to it.
String dvApplyPageHtml(String html, String content, {String? path}) {
  final cleaned =
      html.replaceAll(RegExp('$_open.*?$_close\n?', dotAll: true), '');
  if (content.trim().isEmpty) return cleaned;

  final at = _insertionPoint(cleaned);
  // No body to put it in. Unchanged beats inventing structure around
  // someone's template.
  if (at < 0) return cleaned;

  final buffer = StringBuffer()
    ..writeln(_open)
    ..writeln(dvFallbackStyle)
    ..writeln(dvTakeoverScrollScript)
    ..writeln(_openFallback(path))
    ..writeln(dvFindableHtml(content.trim()))
    ..writeln('</div>')
    ..writeln(_close);
  return cleaned.substring(0, at) + buffer.toString() + cleaned.substring(at);
}
