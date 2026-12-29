/// Data in a captured page: what it says from the project's representative
/// capture answers (`capture/answers.json`, gap H12).
///
/// The build's capture runs the app with no backend. With the project's
/// answers a page that draws from its data is captured with its rows, so its
/// SSR-first layout has the boxes the app's first frame has. Those answers
/// are a sample, not the request's data: every run the capture drew from
/// them is marked ([dvMarkCaptureData]), and the one render function serves
/// a marked run only when the request's own page data says the same words
/// ([dvKeepConfirmedData]). A page with no page data (the static `web`
/// build, a route with no resolver) says none of them.
library;

import 'dart:convert' show HtmlEscape, HtmlEscapeMode;

/// The attribute a run drawn from a capture answer carries: its words.
const String dvCaptureDataAttribute = 'data-dv-data';

const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);

/// The elements a run of text can be marked on: never a container, so
/// leaving one out never takes the page's own words with it.
const Set<String> _runTags = <String>{
  'span', 'a', 'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'label', 'strong',
  'em', 'b', 'i', 'small', 'td', 'th', 'button', 'figcaption', 'dt', 'dd',
  'blockquote', 'time', 'mark', 'q', 'cite', 'abbr', 'sub', 'sup', 'u', 's',
};

const Set<String> _void = <String>{
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta',
  'source', 'track', 'wbr',
};

final RegExp _token = RegExp(r'<!--[\s\S]*?-->|<[^>]*>');
final RegExp _tagName = RegExp(r'^<(/?)([A-Za-z][A-Za-z0-9-]*)');
final RegExp _painted = RegExp(r'#(dvp\d+)::before\{content:"((?:[^"\\]|\\.)*)"\}');

/// [text] as the words a reader sees, for comparing: entities decoded, digit
/// groups joined (`45,000` is `45000`), every run of what is not a letter or
/// digit one space, lower case, with a space at each end.
String _words(String text) {
  final String decoded = _entities(text).replaceAllMapped(
    RegExp(r'(\d)[,.   ](?=\d{3}(?!\d))'),
    (Match match) => match.group(1)!,
  );
  final String folded = decoded
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
  return folded.isEmpty ? '' : ' $folded ';
}

/// Whether [value] carries enough to be told apart from ordinary words:
/// three letters or digits, or a number of two digits or more.
bool _meaningful(String words) {
  final String bare = words.replaceAll(' ', '');
  if (RegExp(r'^\d+$').hasMatch(bare)) return bare.length >= 2;
  return bare.length >= 3;
}

String _entities(String text) => text
    .replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (Match match) {
      final int? code = int.tryParse(match.group(2)!, radix: match.group(1)!.isEmpty ? 10 : 16);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    })
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&');

String _cssText(String content) => content.replaceAllMapped(
      RegExp(r'\\([0-9a-fA-F]{1,6}) ?|\\(.)'),
      (Match match) => match.group(1) != null
          ? String.fromCharCode(int.parse(match.group(1)!, radix: 16))
          : match.group(2)!,
    );

/// [html] with each run that says one of [values] marked with
/// [dvCaptureDataAttribute], whose value is the run's words: a text run of
/// the document, or a word the decor layer paints (`#dvpN::before`). A
/// number is found however it is grouped (`45000` in `₦45,000`). Values of
/// fewer than three letters (two digits for a number) are ignored: they say
/// too little to be told from the page's own words.
String dvMarkCaptureData(String html, Iterable<String> values) {
  final List<String> needles = <String>[
    for (final String value in values)
      if (_meaningful(_words(value))) _words(value),
  ];
  if (needles.isEmpty) return html;
  bool says(String text) {
    final String words = _words(text);
    return words.isNotEmpty && needles.any(words.contains);
  }

  // Where each marked element's opening tag ends, and its words.
  final Map<int, String> marks = <int, String>{};
  final List<(String, int)> open = <(String, int)>[];
  String? raw;
  int cursor = 0;
  void text(String run) {
    if (raw != null || run.trim().isEmpty || open.isEmpty) return;
    final (String name, int tagEnd) = open.last;
    if (!_runTags.contains(name) || !says(run)) return;
    final String words = _entities(run).replaceAll(RegExp(r'\s+'), ' ').trim();
    marks[tagEnd] = marks[tagEnd] == null ? words : '${marks[tagEnd]} $words';
  }

  for (final RegExpMatch match in _token.allMatches(html)) {
    text(html.substring(cursor, match.start));
    cursor = match.end;
    final String tag = match.group(0)!;
    final RegExpMatch? name = _tagName.firstMatch(tag);
    if (name == null) continue;
    final String tagName = name.group(2)!.toLowerCase();
    if (raw != null) {
      if (name.group(1) == '/' && tagName == raw) raw = null;
      continue;
    }
    if (name.group(1) == '/') {
      final int index = open.lastIndexWhere(((String, int) element) => element.$1 == tagName);
      if (index >= 0) open.removeRange(index, open.length);
      continue;
    }
    if (tagName == 'style' || tagName == 'script' || tagName == 'title') {
      raw = tagName;
      continue;
    }
    if (_void.contains(tagName) || tag.endsWith('/>')) continue;
    open.add((tagName, match.end - 1));
  }
  text(html.substring(cursor));

  // The decor layer's painted words.
  final Map<String, String> painted = <String, String>{
    for (final RegExpMatch match in _painted.allMatches(html))
      if (says(_cssText(match.group(2)!))) match.group(1)!: _cssText(match.group(2)!).trim(),
  };
  if (painted.isNotEmpty) {
    for (final RegExpMatch match in RegExp(r'<[A-Za-z][A-Za-z0-9-]*\b[^>]*\sid="(dvp\d+)"[^>]*>').allMatches(html)) {
      final String? words = painted[match.group(1)];
      if (words != null) marks[match.end - (match.group(0)!.endsWith('/>') ? 2 : 1)] = words;
    }
  }
  if (marks.isEmpty) return html;
  final List<int> at = marks.keys.toList()..sort();
  final StringBuffer out = StringBuffer();
  int from = 0;
  for (final int position in at) {
    out
      ..write(html.substring(from, position))
      ..write(' $dvCaptureDataAttribute="${_attribute.convert(marks[position]!)}"');
    from = position;
  }
  out.write(html.substring(from));
  return out.toString();
}

final RegExp _marked = RegExp('<([A-Za-z][A-Za-z0-9-]*)\\b[^>]*?\\s$dvCaptureDataAttribute="([^"]*)"[^>]*>');

/// [html] with only the marked runs ([dvMarkCaptureData]) whose words
/// [confirmed] says: the request's page data. Every other one is left out
/// with everything inside it, and a heading, paragraph, item or link left
/// with no words is left out too: no empty heading reaches a screen reader.
/// A run that stays loses its mark. Each line of [confirmed] is one thing
/// the request says; a run is kept when one of them says all of its words.
String dvKeepConfirmedData(String html, String confirmed) {
  if (!html.contains(dvCaptureDataAttribute)) return html;
  final List<String> said = <String>[
    for (final String line in confirmed.split('\n'))
      if (_words(line).isNotEmpty) _words(line),
  ];
  final StringBuffer out = StringBuffer();
  int cursor = 0;
  for (RegExpMatch? match = _marked.firstMatch(html); match != null; match = _marked.allMatches(html, cursor).firstOrNull) {
    final String words = _words(match.group(2)!);
    out.write(html.substring(cursor, match.start));
    if (words.isEmpty || said.any((String line) => line.contains(words))) {
      out.write(match.group(0)!.replaceFirst(' $dvCaptureDataAttribute="${match.group(2)}"', ''));
      cursor = match.end;
    } else {
      cursor = _elementEnd(html, match.group(1)!.toLowerCase(), match.end, selfClosing: match.group(0)!.endsWith('/>'));
    }
  }
  out.write(html.substring(cursor));
  String kept = out.toString();
  // Blocks left with nothing in them, from the inside out.
  final RegExp empty = RegExp(r'<(h[1-6]|p|li|a|span|strong|em|label|dt|dd|figcaption|blockquote)\b[^>]*>\s*</\1>', caseSensitive: false);
  for (String before = ''; before != kept;) {
    before = kept;
    kept = kept.replaceAll(empty, '');
  }
  return kept;
}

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
  return html.length;
}
