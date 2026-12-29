/// Lists whose length changes by request, in a captured SSR-first page.
///
/// The app marks such a list (`DVModifier.pageRows(name)` on each row; the
/// framework does it for the lists it builds itself), the build writes each
/// row as `<div data-dv-row="name">` and marks each piece the decor layer
/// paints for it `data-dv-row="name|<index>"`, and the route's page data
/// gives the request's rows (`DVPageData.rows`). [dvFitPageRows] lays the
/// captured page out with that many rows: the rows' slots say the request's
/// text, a row past the captured ones is the last captured line repeated a
/// line on (a list one row a line, a grid of cards as many as the capture
/// put on a line), a row the request does not have is left out, and what
/// follows the list moves by the lines added or removed at every width the
/// page was captured at, while what holds the list grows or shrinks with it.
library;

import 'dart:convert' show HtmlEscape, HtmlEscapeMode;
import 'dart:math' as math;

import 'dart:convert' show jsonDecode;

import 'page_data.dart' show dvSafeImageSource;

part 'capture_alignment.dart';

/// The attribute a row of a request-sized list carries.
const String dvPageRowAttribute = 'data-dv-row';

const HtmlEscape _text = HtmlEscape(HtmlEscapeMode.element);
const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);

/// A length the layout writes: `px + vw + dvh`.
class _Length {
  const _Length(this.px, [this.vw = 0, this.vh = 0]);

  static _Length? parse(String value) {
    String text = value.trim();
    if (text.endsWith('!important')) return null;
    if (text.startsWith('calc(') && text.endsWith(')')) text = text.substring(5, text.length - 1);
    double px = 0, vw = 0, vh = 0;
    final String compact = text.replaceAll(RegExp(r'\s*\+\s*'), ' ').trim();
    if (compact.isEmpty) return null;
    for (final String term in compact.split(RegExp(r'\s+'))) {
      final RegExpMatch? match = RegExp(r'^(-?[0-9.]+)(px|vw|dvh)?$').firstMatch(term);
      if (match == null) return null;
      final double number = double.parse(match.group(1)!);
      switch (match.group(2)) {
        case 'vw':
          vw += number;
        case 'dvh':
          vh += number;
        default:
          px += number;
      }
    }
    return _Length(px, vw, vh);
  }

  final double px, vw, vh;

  _Length operator +(_Length other) => _Length(px + other.px, vw + other.vw, vh + other.vh);
  _Length operator -(_Length other) => _Length(px - other.px, vw - other.vw, vh - other.vh);
  _Length operator *(int times) => _Length(px * times, vw * times, vh * times);

  double at(double width, double height) => px + vw * width / 100 + vh * height / 100;

  @override
  String toString() {
    final List<String> terms = <String>[
      if (px.abs() >= 0.005 || (vw.abs() < 0.005 && vh.abs() < 0.005)) '${_number(px)}px',
      if (vw.abs() >= 0.005) '${_number(vw)}vw',
      if (vh.abs() >= 0.005) '${_number(vh)}dvh',
    ];
    return terms.length == 1 ? terms.single : 'calc(${terms.join(' + ')})';
  }
}

String _number(double value) {
  final String fixed = value.toStringAsFixed(2);
  final String trimmed = fixed.contains('.') ? fixed.replaceFirst(RegExp(r'\.?0+$'), '') : fixed;
  return trimmed == '-0' ? '0' : trimmed;
}

/// One rule of the layout's stylesheet for an id (or `.dvl`).
class _Rule {
  _Rule(this.selectors, this.minWidth, this.dark, this.body);

  /// The rule's selectors: `#id`, `#id::before` or `.dvl`.
  final List<String> selectors;
  final int minWidth;
  final bool dark;
  final String body;

  String? operator [](String property) {
    String? found;
    for (final String declaration in body.split(';')) {
      final int colon = declaration.indexOf(':');
      if (colon > 0 && declaration.substring(0, colon).trim() == property) {
        found = declaration.substring(colon + 1).trim();
      }
    }
    return found;
  }
}

/// Every id rule of [html]'s layout stylesheets, in the order they apply.
List<_Rule> _rules(String html) {
  final List<_Rule> rules = <_Rule>[];
  for (final RegExpMatch style in RegExp(r'<style class="dvl-style">([\s\S]*?)</style>').allMatches(html)) {
    final String css = style.group(1)!;
    final List<(int minWidth, bool dark)> stack = <(int, bool)>[];
    int start = 0;
    for (int index = 0; index < css.length; index++) {
      final String char = css[index];
      if (char == '{') {
        final String prelude = css.substring(start, index).trim();
        final (int minWidth, bool dark) outer = stack.isEmpty ? (0, false) : stack.last;
        final List<String> selectors = prelude.split(',');
        if (selectors.every((String selector) => RegExp(r'^(#[A-Za-z0-9_-]+(::before)?|\.dvl)$').hasMatch(selector))) {
          final int end = css.indexOf('}', index);
          rules.add(_Rule(selectors, outer.$1, outer.$2, css.substring(index + 1, end)));
          index = end;
          start = end + 1;
          continue;
        }
        final RegExpMatch? width = RegExp(r'^@media \(min-width:(\d+)px\)$').firstMatch(prelude);
        stack.add((
          width == null ? outer.$1 : int.parse(width.group(1)!),
          outer.$2 || prelude.contains('prefers-color-scheme:dark'),
        ));
        start = index + 1;
      } else if (char == '}') {
        if (stack.isNotEmpty) stack.removeLast();
        start = index + 1;
      } else if (char == ';' && stack.isEmpty) {
        start = index + 1;
      }
    }
  }
  return rules;
}

/// The rows of one list in the document: where each starts and ends, and
/// the ids in it (its own, then its decor pieces').
class _Row {
  _Row(this.start, this.end, this.ids, this.samples);
  final int start, end;
  final List<String> ids;

  /// The text the capture's row said in each slot.
  final Map<String, String> samples;
}

final RegExp _slot = RegExp(r'<span data-dv-slot="([A-Za-z0-9._-]+)">([^<]*)</span>');

Map<String, String> _samples(String markup) => <String, String>{
      for (final RegExpMatch slot in _slot.allMatches(markup)) slot.group(1)!: _entities(slot.group(2)!),
    };

String _entities(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&amp;', '&');

/// A rule's body with each slot's sample text, where the decor layer paints
/// it (`content:"..."`), saying the request's text instead.
String _painted(String body, Map<String, String> samples, Map<String, String> values) {
  String out = body;
  samples.forEach((String slot, String sample) {
    final String? value = values[slot];
    if (value != null && sample.isNotEmpty) out = out.replaceAll(_cssString(sample), _cssString(value));
  });
  return out;
}

/// [text] inside a CSS string, escaped as the layout escapes it
/// (ssr_first_layout.dart), so a sample is found where it painted it.
String _cssString(String text) {
  final StringBuffer out = StringBuffer();
  for (final int rune in text.runes) {
    if (rune == 0x22 || rune == 0x5C || rune == 0x3C || rune == 0x3E || rune < 0x20 || rune > 0x7E) {
      out.write('\\${rune.toRadixString(16)} ');
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// A row's picture ([tag], when it is an `<img>`) showing the request's
/// (`@src` in the row), or nothing when the request gives none that may be
/// shown: never the capture's sample.
String _pictured(String tag, Map<String, String> values) {
  if (!tag.startsWith('<img')) return tag;
  final String? source = values['@src'];
  final String without = tag.replaceAll(RegExp(r'\ssrc="[^"]*"'), '').replaceAll(_mark, '');
  if (source == null || !dvSafeImageSource(source)) return without;
  return without.replaceFirst('<img', '<img src="${_attribute.convert(source)}"');
}

final RegExp _mark = RegExp(r'\sdata-dv-data(-name|-src)?="[^"]*"');

final RegExp _idAttribute = RegExp(r'\sid="([^"]+)"');

/// [html] laid out with [rows]' rows for each list they name, or null when
/// a list cannot be laid out from the capture: the page has no such list,
/// rows of the list differ in what they hold, or the step from one line of
/// it to the next is not in the capture (one line captured and the request
/// has another). The caller then serves the request's document instead.
String? dvFitPageRows(String html, Map<String, List<Map<String, String>>> rows) {
  String page = html;
  for (final MapEntry<String, List<Map<String, String>>> list in rows.entries) {
    final _Fitted? fitted = _fit(page, list.key, list.value);
    if (fitted == null) return null;
    // Each list's moves are in the page before the next is laid out, so a
    // list further down starts where the one above left it.
    page = _withSheet(fitted.html, fitted.css);
  }
  return page;
}

/// [page] with [css] as one more layout stylesheet, after the others so it
/// wins.
String _withSheet(String page, String css) {
  if (css.isEmpty) return page;
  final String sheet = '<style class="dvl-style">@media screen and (scripting:enabled){'
      'html:not([data-dv-app]):not([data-dv-plain]){$css}}</style>';
  final int close = page.lastIndexOf('</div>');
  return close < 0 ? '$page$sheet' : '${page.substring(0, close)}$sheet${page.substring(close)}';
}

class _Fitted {
  _Fitted(this.html, this.css);
  final String html, css;
}

_Fitted? _fit(String html, String name, List<Map<String, String>> wanted) {
  final String open = '<div $dvPageRowAttribute="${_attribute.convert(name)}">';
  final List<_Row> captured = <_Row>[];
  for (int at = html.indexOf(open); at >= 0; at = html.indexOf(open, at + 1)) {
    final int end = _elementEnd(html, at + open.length);
    final String piece = html.substring(at, end);
    captured.add(_Row(at, end, <String>[for (final RegExpMatch id in _idAttribute.allMatches(piece)) id.group(1)!], _samples(piece)));
  }
  if (captured.isEmpty) return null;
  // Each row's decor pieces.
  final RegExp decor = RegExp('<(?:i|img)\\s[^>]*?\\bid="([^"]+)"[^>]*?\\s$dvPageRowAttribute="${RegExp.escape(_attribute.convert(name))}\\|(\\d+)"[^>]*>(?:</i>)?');
  final Map<int, List<(String id, int start, int end)>> pieces = <int, List<(String, int, int)>>{};
  for (final RegExpMatch piece in decor.allMatches(html)) {
    pieces.putIfAbsent(int.parse(piece.group(2)!), () => <(String, int, int)>[]).add((piece.group(1)!, piece.start, piece.end));
  }
  return _layRows(
    html,
    captured,
    pieces,
    wanted.length,
    name: name,
    rewrite: (String markup, int from, int to) =>
        markup.startsWith('<i') ? _pictured(markup, wanted[to]) : _filled(markup, wanted[to]),
    repaint: (String css, int from, int to) => _painted(css, captured[from].samples, wanted[to]),
  );
}

/// A rewrite of a captured row's markup (or of a piece's tag, or of the CSS
/// that paints a piece's words) from what row [from] said to what the
/// request's row [to] says.
typedef _Rewrite = String Function(String markup, int from, int to);

/// [html] with [captured]'s rows (each one stretch of the document, with
/// [pieces] of the decor layer by row) laid out as [want] rows: the rows
/// past [want] left out, new ones made from the last captured row, each
/// rewritten by [rewrite] and [repaint], and what follows moved.
_Fitted? _layRows(
  String html,
  List<_Row> captured,
  Map<int, List<(String id, int start, int end)>> pieces,
  int want, {
  required _Rewrite rewrite,
  required _Rewrite repaint,
  String? name,
}) {
  // Where the decor layer paints each piece's words.
  final Map<String, RegExpMatch> paints = <String, RegExpMatch>{
    for (final RegExpMatch paint in RegExp(r'#([A-Za-z0-9_-]+)::before\{content:"((?:[^"\\]|\\.)*)"\}').allMatches(html)) paint.group(1)!: paint,
  };
  final int had = captured.length;
  final List<List<String>> ids = <List<String>>[
    for (int row = 0; row < had; row++) <String>[...captured[row].ids, for (final (String id, int _, int _) in pieces[row] ?? const <(String, int, int)>[]) id],
  ];
  if (ids.any((List<String> row) => row.length != ids.first.length || row.isEmpty)) return null;

  final List<_Rule> rules = _rules(html);
  final List<int> ranges = <int>{0, for (final _Rule rule in rules) if (!rule.dark) rule.minWidth}.toList()..sort();
  String? value(String selector, String property, int range) {
    String? found;
    for (final _Rule rule in rules) {
      if (rule.selectors.contains(selector) && !rule.dark && rule.minWidth <= range) found = rule[property] ?? found;
    }
    return found;
  }

  _Length? length(String selector, String property, int range) {
    final String? text = value(selector, property, range);
    return text == null ? null : _Length.parse(text);
  }

  final Set<String> group = <String>{for (final List<String> row in ids) ...row};
  final StringBuffer css = StringBuffer();
  // The rows the request has past the captured ones: the last captured row's
  // markup, with its own ids.
  final String template = html.substring(captured.last.start, captured.last.end);
  final List<(String, int, int)> templatePieces = pieces[had - 1] ?? const <(String, int, int)>[];
  String renamed(String markup, int row) => markup.replaceAllMapped(_idAttribute, (Match id) => ' id="${id.group(1)}_$row"');

  for (final int range in ranges) {
    final double width = math.max(range, 360).toDouble();
    final double height = width <= 480 ? 844 : 900;
    final List<_Length?> tops = <_Length?>[for (final List<String> row in ids) length('#${row.first}', 'top', range)];
    if (tops.any((_Length? top) => top == null)) return null;
    final double first = tops.first!.at(width, height);
    final int perLine = math.max(1, tops.where((_Length? top) => (top!.at(width, height) - first).abs() < 1).length);
    final int linesHad = (had + perLine - 1) ~/ perLine, linesWant = (want + perLine - 1) ~/ perLine;
    _Length? step;
    if (had > perLine) step = tops[perLine]! - tops.first!;
    if (step == null && (linesWant != linesHad || want > had)) return null;
    double bottom = double.negativeInfinity;
    for (final String id in group) {
      final _Length? top = length('#$id', 'top', range), tall = length('#$id', 'height', range);
      if (top != null) bottom = math.max(bottom, top.at(width, height) + (tall?.at(width, height) ?? 0));
    }
    final StringBuffer block = StringBuffer();
    for (int row = had; row < want; row++) {
      final int line = row ~/ perLine, source = math.min(had - 1, (linesHad - 1) * perLine + row % perLine);
      final int sourceLine = source ~/ perLine;
      for (int index = 0; index < ids[had - 1].length; index++) {
        final String clone = '${ids[had - 1][index]}_$row';
        final String from = '#${ids[source][index]}';
        final List<String> geometry = <String>[
          for (final String property in const <String>['left', 'top', 'width', 'height'])
            if (value(from, property, range) != null)
              property == 'top' && length(from, 'top', range) != null
                  ? 'top:${length(from, 'top', range)! + step! * (line - sourceLine)}'
                  : '$property:${value(from, property, range)}',
        ];
        block.write('#$clone{${geometry.join(';')}}');
      }
    }
    final _Length delta = step == null ? const _Length(0) : step * (linesWant - linesHad);
    if (delta.at(width, height).abs() >= 0.01 || delta.vw != 0 || delta.vh != 0) {
      final Set<String> selectors = <String>{
        for (final _Rule rule in rules)
          for (final String selector in rule.selectors)
            if (!selector.contains('::')) selector,
      };
      for (final String selector in selectors) {
        if (selector != '.dvl' && group.contains(selector.substring(1))) continue;
        if (value(selector, 'position', range) == 'fixed') continue;
        final _Length? top = length(selector, 'top', range), tall = length(selector, 'height', range);
        if (selector == '.dvl') {
          if (tall != null) block.write('.dvl{height:${tall + delta}}');
          continue;
        }
        if (top == null) continue;
        final double at = top.at(width, height);
        if (at >= bottom - 0.5) {
          block.write('$selector{top:${top + delta}}');
        } else if (tall != null && at <= first + 0.5 && at + tall.at(width, height) >= bottom - 0.5) {
          block.write('$selector{height:${tall + delta}}');
        }
      }
    }
    if (block.isEmpty) continue;
    css.write(range == 0 ? block : '@media (min-width:${range}px){$block}');
  }

  // The markup: rows filled, past ones left out, new ones added.
  final StringBuffer document = StringBuffer();
  int cursor = 0;
  final List<(int start, int end, String replacement)> edits = <(int, int, String)>[];
  for (int row = 0; row < had; row++) {
    final String markup = html.substring(captured[row].start, captured[row].end);
    edits.add((captured[row].start, captured[row].end, row < want ? rewrite(markup, row, row) : ''));
    for (final (String id, int start, int end) in pieces[row] ?? const <(String, int, int)>[]) {
      if (row >= want) {
        edits.add((start, end, ''));
        // Its painted words go with it: a row the request does not have
        // says nothing anywhere in the page.
        if (paints[id] case final RegExpMatch paint) edits.add((paint.start, paint.end, ''));
        continue;
      }
      // A piece that paints a slot's words paints the request's, and they
      // are no longer the capture's sample; a picture is the request's.
      final String tag = html.substring(start, end);
      String piece = rewrite(tag, row, row);
      final RegExpMatch? paint = paints[id];
      if (paint != null) {
        final String said = repaint(paint.group(0)!, row, row);
        if (said != paint.group(0)) {
          edits.add((paint.start, paint.end, said));
          piece = piece.replaceAll(_mark, '');
        }
      }
      if (piece != tag) edits.add((start, end, piece));
    }
  }
  if (want > had) {
    final StringBuffer added = StringBuffer();
    for (int row = had; row < want; row++) {
      added.write(rewrite(renamed(template, row), had - 1, row));
    }
    edits.add((captured.last.end, captured.last.end, added.toString()));
    final StringBuffer addedPieces = StringBuffer();
    for (int row = had; row < want; row++) {
      for (final (String id, int start, int end) in templatePieces) {
        addedPieces.write(rewrite(html.substring(start, end), had - 1, row)
            .replaceAll(_mark, '')
            .replaceFirst(' id="$id"', ' id="${id}_$row"')
            .replaceFirst(RegExp('$dvPageRowAttribute="[^"|]*\\|\\d+"'), '$dvPageRowAttribute="${_attribute.convert(name ?? '')}|$row"'));
      }
    }
    if (templatePieces.isNotEmpty) edits.add((templatePieces.last.$3, templatePieces.last.$3, addedPieces.toString()));
    // The new rows' own look (font, colour, painted words) is the template's.
    final StringBuffer copies = StringBuffer();
    for (final _Rule rule in rules) {
      final List<String> template = <String>[
        for (final String selector in rule.selectors)
          if (selector.startsWith('#') && ids[had - 1].contains(selector.substring(1).split('::').first)) selector,
      ];
      if (template.isEmpty) continue;
      for (int row = had; row < want; row++) {
        final String body = template.any((String selector) => selector.endsWith('::before'))
            ? repaint(rule.body, had - 1, row)
            : rule.body;
        final String copy = '${template.map((String selector) => selector.replaceFirstMapped(RegExp(r'^#([A-Za-z0-9_-]+)'), (Match id) => '#${id.group(1)}_$row')).join(',')}{$body}';
        copies.write(rule.minWidth == 0 && !rule.dark
            ? copy
            : rule.dark
                ? '@media (prefers-color-scheme:dark){${rule.minWidth == 0 ? copy : '@media (min-width:${rule.minWidth}px){$copy}'}}'
                : '@media (min-width:${rule.minWidth}px){$copy}');
      }
    }
    final StringBuffer withCopies = StringBuffer()..write(copies)..write(css);
    css
      ..clear()
      ..write(withCopies);
  }
  edits.sort(((int, int, String) a, (int, int, String) b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  for (final (int start, int end, String replacement) in edits) {
    document
      ..write(html.substring(cursor, start))
      ..write(replacement);
    cursor = end;
  }
  document.write(html.substring(cursor));
  return _Fitted(document.toString(), css.toString());
}

/// A row's markup with each slot saying [values]' text. The sample text it
/// replaced is replaced in the row's names (aria-label, title, alt) too, and
/// an element whose text or name now says the request's is no longer marked
/// as the capture's sample (capture_data.dart).
String _filled(String markup, Map<String, String> values) {
  final Map<String, String> replaced = <String, String>{};
  final String filled = markup.replaceAllMapped(_slot, (Match slot) {
    final String? text = values[slot.group(1)];
    if (text == null) return slot.group(0)!;
    replaced[_entities(slot.group(2)!)] = text;
    return '<span data-dv-slot="${slot.group(1)}">${_text.convert(text)}</span>';
  });
  if (replaced.isEmpty) return filled;
  return filled.replaceAllMapped(RegExp(r'<[A-Za-z][^>]*>'), (Match tag) {
    String said = tag.group(0)!;
    bool named = false;
    said = said.replaceAllMapped(RegExp(r'\s(aria-label|title|alt)="([^"]*)"'), (Match name) {
      String text = _entities(name.group(2)!);
      replaced.forEach((String before, String after) {
        if (before.isNotEmpty && text.contains(before)) {
          text = text.replaceAll(before, after);
          named = true;
        }
      });
      return ' ${name.group(1)}="${_attribute.convert(text)}"';
    });
    if (named) said = said.replaceAll(RegExp(r'\sdata-dv-data-name="[^"]*"'), '');
    return said;
  }).replaceAllMapped(RegExp(r'(<[A-Za-z][^>]*?)\sdata-dv-data="[^"]*"([^>]*>)((?:<[^>/]+>)*<span data-dv-slot=)'), (Match run) => '${run.group(1)}${run.group(2)}${run.group(3)}');
}

int _elementEnd(String html, int from) {
  final RegExp tags = RegExp(r'<(/?)div\b[^>]*>', caseSensitive: false);
  int depth = 1;
  for (final RegExpMatch tag in tags.allMatches(html, from)) {
    if (tag.group(1) == '/') {
      depth--;
      if (depth == 0) return tag.end;
    } else {
      depth++;
    }
  }
  return html.length;
}
