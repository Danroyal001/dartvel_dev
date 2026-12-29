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

import 'dart:convert' show HtmlEscape, HtmlEscapeMode, jsonDecode, jsonEncode;

/// The attribute a run drawn from a capture answer carries: the sample values
/// it says, as a JSON list. The request confirms the values; the words around
/// them ("Call the hotel on …") are the app's own.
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
///
/// A picture whose address carries one of [ids] (the sample's id-like texts,
/// [dvCaptureSampleIds]: a room photo's `?id=`) is marked with
/// `$_srcAttribute`: it is the sample's picture, and is never served as it
/// is (see [dvKeepConfirmedData]).
String dvMarkCaptureData(String html, Iterable<String> values, {Iterable<String> ids = const <String>[]}) =>
    _markPictures(_markWords(html, values), ids);

/// The mark on a picture whose address carries the sample's ids.
const String _srcAttribute = '$dvCaptureDataAttribute-src';

String _markPictures(String html, Iterable<String> ids) {
  final List<String> needles = <String>[for (final String id in ids) if (id.length >= 6) id];
  if (needles.isEmpty) return html;
  return html.replaceAllMapped(RegExp(r'<img\b[^>]*?\ssrc="([^"]*)"[^>]*?(/?)>'), (Match tag) {
    final String address = _decoded(_entities(tag.group(1)!));
    final List<String> found = <String>[for (final String id in needles) if (address.contains(id)) id];
    if (found.isEmpty || tag.group(0)!.contains(' $_srcAttribute=')) return tag.group(0)!;
    final String end = tag.group(2)!.isEmpty ? '>' : '/>';
    final String open = tag.group(0)!.substring(0, tag.group(0)!.length - end.length);
    return '$open $_srcAttribute="${_attribute.convert(jsonEncode(found))}"$end';
  });
}

String _markWords(String html, Iterable<String> values) {
  final Map<String, String> needles = <String, String>{
    for (final String value in values)
      if (_meaningful(_words(value))) _words(value): value,
  };
  if (needles.isEmpty) return html;
  // The sample values [text] says, longest first, without one that is part
  // of a longer one it also says.
  List<String> says(String text) {
    final String words = _words(text);
    if (words.isEmpty) return const <String>[];
    final List<String> found = <String>[
      for (final MapEntry<String, String> needle in needles.entries)
        if (words.contains(needle.key)) needle.key,
    ]..sort((String a, String b) => b.length.compareTo(a.length));
    final List<String> kept = <String>[];
    for (final String needle in found) {
      if (!kept.any((String longer) => longer.contains(needle))) kept.add(needle);
    }
    return <String>[for (final String needle in kept) needles[needle]!];
  }

  // Where each marked element's opening tag ends, and the values it says.
  final Map<int, List<String>> marks = <int, List<String>>{};
  // A container whose name says one: only the name is the sample's.
  final Map<int, List<String>> names = <int, List<String>>{};
  final List<(String, int)> open = <(String, int)>[];
  String? raw;
  int cursor = 0;
  void text(String run) {
    if (raw != null || run.trim().isEmpty || open.isEmpty) return;
    final (String name, int tagEnd) = open.last;
    if (!_runTags.contains(name)) return;
    final List<String> said = says(run);
    if (said.isEmpty) return;
    marks[tagEnd] = <String>{...?marks[tagEnd], ...said}.toList();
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
    final int tagEnd = match.end - (tag.endsWith('/>') ? 2 : 1);
    // The name a label gives the element is said as well.
    final List<String> named = <String>[
      for (final RegExpMatch name in _name.allMatches(tag)) ...says(_entities(name.group(2)!)),
    ];
    // So is the address a link goes to: a call to the sample's phone, a chat
    // whose message names the sample hotel.
    if (tagName == 'a') {
      final RegExpMatch? href = RegExp(r'\shref="([^"]*)"').firstMatch(tag);
      if (href != null) {
        final String address = _decoded(_entities(href.group(1)!));
        named.addAll(says(address));
        // A phone number, however the address writes it: its digits, and
        // its digits without the trunk 0 (wa.me/234... for 0800...).
        final String digits = address.replaceAll(RegExp(r'\D'), '');
        for (final String value in values) {
          if (RegExp(r'\p{L}', unicode: true).hasMatch(value)) continue;
          final String number = value.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
          if (number.length >= 7 && digits.contains(number) && !named.contains(value)) named.add(value);
        }
      }
    }
    if (named.isNotEmpty) {
      if (_runTags.contains(tagName) || _void.contains(tagName)) {
        marks[tagEnd] = <String>{...?marks[tagEnd], ...named}.toList();
      } else {
        names[tagEnd] = named.toSet().toList();
      }
    }
    if (_void.contains(tagName) || tag.endsWith('/>')) continue;
    open.add((tagName, tagEnd));
  }
  text(html.substring(cursor));

  // The decor layer's painted words.
  final Map<String, List<String>> painted = <String, List<String>>{
    for (final RegExpMatch match in _painted.allMatches(html))
      if (says(_cssText(match.group(2)!)).isNotEmpty) match.group(1)!: says(_cssText(match.group(2)!)),
  };
  if (painted.isNotEmpty) {
    for (final RegExpMatch match in RegExp(r'<[A-Za-z][A-Za-z0-9-]*\b[^>]*\sid="(dvp\d+)"[^>]*>').allMatches(html)) {
      final List<String>? words = painted[match.group(1)];
      if (words != null) marks[match.end - (match.group(0)!.endsWith('/>') ? 2 : 1)] = words;
    }
  }
  if (marks.isEmpty && names.isEmpty) return html;
  final List<int> at = <int>{...marks.keys, ...names.keys}.toList()..sort();
  final StringBuffer out = StringBuffer();
  int from = 0;
  for (final int position in at) {
    out.write(html.substring(from, position));
    if (marks[position] != null) out.write(' $dvCaptureDataAttribute="${_attribute.convert(jsonEncode(marks[position]))}"');
    if (names[position] != null) out.write(' $_nameAttribute="${_attribute.convert(jsonEncode(names[position]))}"');
    from = position;
  }
  out.write(html.substring(from));
  return out.toString();
}

/// [address] with its percent-escapes decoded, or as it is when they do not
/// decode.
String _decoded(String address) {
  try {
    return Uri.decodeFull(address);
  } on ArgumentError {
    return address;
  } on FormatException {
    return address;
  }
}

/// The mark on a container whose name says a sample value.
const String _nameAttribute = '$dvCaptureDataAttribute-name';

final RegExp _name = RegExp(r'\s(aria-label|title|alt)="([^"]*)"');
final RegExp _namedMark = RegExp('<[A-Za-z][^>]*?\\s$_nameAttribute="([^"]*)"[^>]*>');

final RegExp _marked = RegExp('<([A-Za-z][A-Za-z0-9-]*)\\b[^>]*?\\s$dvCaptureDataAttribute="([^"]*)"[^>]*>');

/// The sample values of a mark, as words to look for.
List<String> _values(String attribute) {
  final String raw = _entities(attribute);
  Object? list;
  try {
    list = jsonDecode(raw);
  } on FormatException {
    list = <String>[raw];
  }
  return <String>[
    for (final Object? value in list is List ? list : <Object?>[raw])
      if (_words('$value').isNotEmpty) _words('$value'),
  ];
}

/// [html]'s words for telling whether it says something: its text, the
/// names its labels give (`aria-label`) and the words its decor layer paints.
String dvCapturedPageWords(String html) {
  final StringBuffer words = StringBuffer()
    ..write(html.replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>'), ' ').replaceAll(RegExp(r'<[^>]*>'), ' '));
  for (final RegExpMatch match in RegExp(r'\saria-label="([^"]*)"').allMatches(html)) {
    words..write(' \n ')..write(match.group(1));
  }
  for (final RegExpMatch match in _painted.allMatches(html)) {
    words..write(' \n ')..write(_attribute.convert(_cssText(match.group(2)!)));
  }
  return words.toString();
}

/// [html] with only the marked runs ([dvMarkCaptureData]) whose sample values
/// [confirmed] says: the request's page data. Every other one is left out
/// with everything inside it, and a heading, paragraph, item or link left
/// with no words is left out too: no empty heading reaches a screen reader.
/// A run that stays loses its mark. Each line of [confirmed] is one thing
/// the request says; a run is kept when each of its sample values is all in
/// one of them, whatever words the app put around it.
String dvKeepConfirmedData(String html, String confirmed) {
  if (!html.contains(dvCaptureDataAttribute)) return html;
  // A picture of the sample's is never the request's.
  html = html.replaceAll(RegExp('<img\\b[^>]*\\s$_srcAttribute="[^"]*"[^>]*>'), '');
  final List<String> said = <String>[
    for (final String line in confirmed.split('\n'))
      if (_words(line).isNotEmpty) _words(line),
  ];
  bool says(String mark) => _values(mark).every((String value) => said.any((String line) => line.contains(value)));
  // A container keeps its contents; a name it was given from the sample goes.
  html = html.replaceAllMapped(_namedMark, (Match match) {
    final String tag = match.group(0)!.replaceFirst(' $_nameAttribute="${match.group(1)}"', '');
    return says(match.group(1)!) ? tag : tag.replaceAll(_name, '');
  });
  final StringBuffer out = StringBuffer();
  int cursor = 0;
  for (RegExpMatch? match = _marked.firstMatch(html); match != null; match = _marked.allMatches(html, cursor).firstOrNull) {
    out.write(html.substring(cursor, match.start));
    if (says(match.group(2)!)) {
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
