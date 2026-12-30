part of 'page_rows.dart';

// The captured page, saying the request's values.
//
// The build captures each page with the project's capture answers
// (`capture/answers.json`): the app asks its own API and is answered with a
// sample, so the captured page says the sample's name, phone, rules and
// rooms, and the build marks each of those words with the sample value it
// came from (capture_data.dart). At request time the server asks the same
// endpoints as the request's own visitor and hands both sets of answers
// here. Each sample value is found in the sample's answers (which field of
// which endpoint said it), the same field is read in the request's, and the
// page says that instead. A list in the answers -- an array, or the lines of
// a text -- whose items the page shows one each is laid out with as many
// rows as the request's list has (page_rows.dart). Anything that cannot be
// lined up this way means no captured page for the request at all (null):
// the caller serves the request's document, and a sample value is never
// shown to anyone it does not belong to.

/// The values the build marks in a captured page, from the bodies of the
/// project's capture answers: every text and each of its lines (but a lone
/// lower-case token such as an id, which says nothing a reader sees), every
/// whole number, and a whole number of hundredths as the whole (kobo, cents).
/// Longest first.
List<String> dvCaptureSampleValues(Iterable<Object?> bodies) {
  final Set<String> found = <String>{};
  for (final Object? body in bodies) {
    for (final _Leaf leaf in _leaves('', body)) {
      for (final (String form, String said) in _forms(leaf.value)) {
        if (form == 'text' || form.startsWith('line')) {
          if (!RegExp(r'^[a-z0-9_.-]+$').hasMatch(said)) found.add(said);
        } else {
          found.add(said);
        }
      }
    }
  }
  return found.toList()..sort((String a, String b) => b.length.compareTo(a.length));
}

/// The id-like texts of the capture answers [bodies] (a photo's id, a room
/// type's): what a picture's address may carry (dvMarkCaptureData's `ids`).
List<String> dvCaptureSampleIds(Iterable<Object?> bodies) {
  final Set<String> found = <String>{};
  for (final Object? body in bodies) {
    for (final _Leaf leaf in _leaves('', body)) {
      final Object? value = leaf.value;
      if (value is String && RegExp(r'^[A-Za-z0-9_-]{6,}$').hasMatch(value) && RegExp(r'[0-9_-]').hasMatch(value)) found.add(value);
    }
  }
  return found.toList()..sort((String a, String b) => b.length.compareTo(a.length));
}

/// [html], a captured page marked from [sample]'s answers, saying what
/// [request]'s answers say in their place, its lists laid out with as many
/// rows as the request's have; or null when the page cannot be made to say
/// the request's values from the capture. Both maps are endpoint
/// (`GET /api/core/site`) to that endpoint's decoded JSON.
String? dvAlignCaptureData(String html, Map<String, Object?> sample, Map<String, Object?> request) {
  if (!html.contains(_markAttribute)) return html;
  final _Answers samples = _Answers(sample);
  String page = html;
  final Set<String> done = <String>{};
  // One list at a time, the page parsed afresh after each: rows move what
  // follows them.
  for (int round = 0; round < 64; round++) {
    final _Page parsed = _Page(page, samples);
    if (parsed.unknown) return null;
    final String? list = parsed.lists.firstWhere((String list) => !done.contains(list), orElse: () => '');
    if (list == null || list.isEmpty) break;
    done.add(list);
    final String? fitted = _alignList(parsed, list, samples, request);
    if (fitted == null) return null;
    page = fitted;
  }
  // What is left says one field each, the same for everyone on the page.
  final _Page parsed = _Page(page, samples);
  if (parsed.unknown) return null;
  final Map<String, String> pairs = parsed.fixedPairs(request);
  final List<(int, int, String)> edits = <(int, int, String)>[];
  for (final (int start, int end) in parsed.markedStretches()) {
    edits.add((start, end, _say(page.substring(start, end), pairs)));
  }
  for (final RegExpMatch paint in _paintRule.allMatches(page)) {
    final String said = _say(paint.group(0)!, pairs, css: true);
    if (said != paint.group(0)) edits.add((paint.start, paint.end, said));
  }
  // A run that still says a sample value keeps its mark: the one render
  // path leaves it out (dvKeepConfirmedData), and the rest of the page is
  // the request's.
  return _sayPictures(_edited(page, edits), samples, request);
}

/// [html] with each picture the sample's ids point to pointing to the
/// request's: every id read at the same place in the request's answers. A
/// picture one of whose ids the request does not have keeps its mark, and
/// the render path leaves it out.
String _sayPictures(String html, _Answers samples, Map<String, Object?> request) =>
    html.replaceAllMapped(RegExp(r'<img\b[^>]*\sdata-dv-data-src="([^"]*)"[^>]*>'), (Match tag) {
      final Object? ids = _decodedValues(tag.group(1)!);
      if (ids is! List) return tag.group(0)!;
      final Map<String, String> pairs = <String, String>{};
      for (final Object? id in ids) {
        if (id is! String) return tag.group(0)!;
        final Set<String?> read = <String?>{
          for (final _Source source in samples.strings)
            if (source.read(samples.json) == id) source.read(request),
        };
        if (read.length != 1 || read.single == null || read.single!.isEmpty) return tag.group(0)!;
        pairs[id] = read.single!;
      }
      return _say(tag.group(0)!, pairs);
    });

Object? _decodedValues(String attribute) {
  try {
    return jsonDecode(_entities(attribute));
  } on FormatException {
    return null;
  }
}

const String _markAttribute = 'data-dv-data';
final RegExp _markedTag = RegExp(r'<([A-Za-z][A-Za-z0-9-]*)\b[^>]*?\sdata-dv-data(?:-name)?="([^"]*)"[^>]*>');
final RegExp _paintRule = RegExp(r'#([A-Za-z0-9_-]+)::before\{content:"((?:[^"\\]|\\.)*)"\}');

String _edited(String page, List<(int, int, String)> edits) {
  edits.sort(((int, int, String) a, (int, int, String) b) => a.$1.compareTo(b.$1));
  final StringBuffer out = StringBuffer();
  int cursor = 0;
  for (final (int start, int end, String replacement) in edits) {
    if (start < cursor) continue;
    out
      ..write(page.substring(cursor, start))
      ..write(replacement);
    cursor = end;
  }
  out.write(page.substring(cursor));
  return out.toString();
}

/// One value in an endpoint's answer, and where it is.
class _Leaf {
  _Leaf(this.path, this.value);

  /// The endpoint, then each key or index down to the value.
  final List<Object> path;
  final Object value;
}

Iterable<_Leaf> _leaves(String endpoint, Object? json, [List<Object>? path]) sync* {
  final List<Object> at = path ?? <Object>[endpoint];
  if (json is Map) {
    for (final MapEntry<Object?, Object?> entry in json.entries) {
      yield* _leaves(endpoint, entry.value, <Object>[...at, '${entry.key}']);
    }
  } else if (json is List) {
    for (int index = 0; index < json.length; index++) {
      yield* _leaves(endpoint, json[index], <Object>[...at, index]);
    }
  } else if (json is String || json is num) {
    yield _Leaf(at, json!);
  }
}

String _spaced(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// What a value says on a page, each with the form it takes: `text`,
/// `line<i>` for the i-th line of a text, `whole`, `hundredths`, `number`.
List<(String, String)> _forms(Object value) {
  if (value is String) {
    final List<String> lines = value.split('\n');
    return <(String, String)>[
      if (_spaced(value).isNotEmpty) ('text', _spaced(value)),
      if (lines.length > 1)
        for (int index = 0; index < lines.length; index++)
          if (_spaced(lines[index]).isNotEmpty) ('line$index', _spaced(lines[index])),
    ];
  }
  if (value is num) {
    if (value == value.roundToDouble()) {
      final int whole = value.toInt();
      return <(String, String)>[
        ('whole', '$whole'),
        if (whole.abs() >= 100 && whole % 100 == 0) ('hundredths', '${whole ~/ 100}'),
      ];
    }
    return <(String, String)>[('number', '$value')];
  }
  return const <(String, String)>[];
}

/// Where a sample value came from: a field of an answer, in a form.
class _Source {
  _Source(this.path, this.form);
  final List<Object> path;
  final String form;

  /// The list this value is an item of, and which item: the innermost
  /// array index in its path, or the line of a text. Null for neither.
  (String list, int index, String field)? get item {
    if (form.startsWith('line')) {
      return ('${path.join('/')}#lines', int.parse(form.substring(4)), 'line');
    }
    final int at = path.lastIndexWhere((Object step) => step is int);
    if (at < 0) return null;
    return (path.sublist(0, at).join('/'), path[at] as int, '${path.sublist(at + 1).join('/')}|$form');
  }

  /// This field in item [index] of its list.
  _Source atItem(int index) {
    if (form.startsWith('line')) return _Source(path, 'line$index');
    final int at = path.lastIndexWhere((Object step) => step is int);
    return _Source(<Object>[...path.sublist(0, at), index, ...path.sublist(at + 1)], form);
  }

  /// What [answers] say here, or null when they say nothing.
  String? read(Map<String, Object?> answers) {
    Object? value = answers[path.first];
    for (final Object step in path.skip(1)) {
      if (step is int) {
        value = value is List && step < value.length ? value[step] : null;
      } else {
        value = value is Map ? value[step] : null;
      }
      if (value == null) return null;
    }
    if (value == null) return null;
    for (final (String form, String said) in _forms(value)) {
      if (form == this.form) return said;
    }
    // A text of one line said as a line, or an empty line.
    if (form.startsWith('line') && value is String) {
      final List<String> lines = value.split('\n');
      final int index = int.parse(form.substring(4));
      return index < lines.length && _spaced(lines[index]).isNotEmpty ? _spaced(lines[index]) : null;
    }
    if (form == 'text' && value is String) return '';
    return null;
  }
}

/// How many items [answers] have in [list] (see [_Source.item]).
int? _count(String list, _Source source, Map<String, Object?> answers) {
  if (list.endsWith('#lines')) {
    final String? text = _Source(source.path, 'text').read(answers);
    if (text == null) return null;
    Object? value = answers[source.path.first];
    for (final Object step in source.path.skip(1)) {
      value = step is int ? (value is List && step < value.length ? value[step] : null) : (value is Map ? value[step] : null);
    }
    return value is String ? value.split('\n').where((String line) => _spaced(line).isNotEmpty).length : null;
  }
  final int at = source.path.lastIndexWhere((Object step) => step is int);
  Object? value = answers[source.path.first];
  for (final Object step in source.path.sublist(1, at)) {
    value = step is int ? (value is List && step < value.length ? value[step] : null) : (value is Map ? value[step] : null);
  }
  return value is List ? value.length : null;
}

/// The sample's answers, by what each value says.
class _Answers {
  _Answers(this.json) {
    for (final MapEntry<String, Object?> answer in json.entries) {
      for (final _Leaf leaf in _leaves(answer.key, answer.value)) {
        for (final (String form, String said) in _forms(leaf.value)) {
          (bySaid[said] ??= <_Source>[]).add(_Source(leaf.path, form));
        }
        if (leaf.value is String && _spaced(leaf.value as String).length >= 3) {
          strings.add(_Source(leaf.path, 'text'));
        }
      }
    }
  }

  final Map<String, Object?> json;
  final Map<String, List<_Source>> bySaid = <String, List<_Source>>{};

  /// Every text of three characters or more, ids included: what an address
  /// (`/room/type-standard`, a picture's `?id=`) may carry.
  final List<_Source> strings = <_Source>[];
}

/// A captured page, read for its marks.
class _Page {
  _Page(this.html, this.samples) {
    _readBlocks();
    for (final RegExpMatch tag in _markedTag.allMatches(html)) {
      final List<String> values = _markValues(tag.group(0)!);
      final List<List<_Source>> sources = <List<_Source>>[];
      for (final String value in values) {
        final List<_Source>? found = samples.bySaid[_spaced(value)];
        if (found == null) {
          unknown = true;
          return;
        }
        sources.add(found);
      }
      final _Mark mark = _Mark(tag.start, tag.end, values, sources);
      final String? piece = RegExp(r'\sid="(dvp[^"]*)"').firstMatch(tag.group(0)!)?.group(1);
      if (tag.start >= layerStart && tag.start < layerEnd && piece != null) {
        mark.piece = piece;
      } else {
        mark.block = blocks.indexWhere(((int, int, String) block) => block.$1 <= tag.start && tag.start < block.$2);
      }
      marks.add(mark);
    }
  }

  final String html;
  final _Answers samples;
  bool unknown = false;
  final List<_Mark> marks = <_Mark>[];

  /// The page's top-level elements: start, end, tag name.
  final List<(int, int, String)> blocks = <(int, int, String)>[];
  int layerStart = -1, layerEnd = -1;

  void _readBlocks() {
    final int layer = html.indexOf('<div class="dvp"');
    if (layer < 0) return;
    layerStart = layer;
    layerEnd = _elementEnd(html, html.indexOf('>', layer) + 1);
    final RegExp tags = RegExp(r'<(/?)([A-Za-z][A-Za-z0-9-]*)\b[^>]*?>');
    int depth = 0, start = -1;
    String name = '';
    for (final RegExpMatch tag in tags.allMatches(html, layerEnd)) {
      final String tagName = tag.group(2)!.toLowerCase();
      final bool closing = tag.group(1) == '/';
      final bool empty = !closing && (_voids.contains(tagName) || tag.group(0)!.endsWith('/>'));
      if (tagName == 'style' && !closing) continue;
      if (tagName == 'style' && closing) continue;
      if (closing) {
        if (depth == 0) break; // the layout's own </div>
        depth--;
        if (depth == 0) blocks.add((start, tag.end, name));
      } else if (empty) {
        if (depth == 0) blocks.add((tag.start, tag.end, tagName));
      } else {
        if (depth == 0) {
          start = tag.start;
          name = tagName;
        }
        depth++;
      }
    }
  }

  /// Each list a mark's value is an item of, first on the page first.
  List<String> get lists => <String>{
        for (final _Mark mark in marks)
          for (final List<_Source> sources in mark.sources)
            for (final _Source source in sources)
              if (source.item case (final String list, int _, String _)) list,
      }.toList();

  /// The item of [list] each mark says, when it says one and only one.
  int? itemOf(_Mark mark, String list) {
    Set<int>? items;
    for (final List<_Source> sources in mark.sources) {
      final Set<int> here = <int>{
        for (final _Source source in sources)
          if (source.item case (final String named, final int index, String _) when named == list) index,
      };
      if (here.isEmpty) continue;
      items = items == null ? here : items.intersection(here);
    }
    return items != null && items.length == 1 ? items.single : null;
  }

  /// The fields of [list] a mark says, as one signature for its kind.
  String signature(_Mark mark, String list, String kind) => '$kind|${<String>{
        for (final List<_Source> sources in mark.sources)
          for (final _Source source in sources)
            if (source.item case (final String named, int _, final String field) when named == list) field,
      }.toList()..sort()}';

  /// Every value left marked that every field it came from in [request]
  /// says the same way: sample to request. A value one of them does not say,
  /// or says otherwise (a sentence worked out from a whole list: "every room
  /// has air conditioning"), is not a pair: its run keeps its mark and the
  /// render path leaves it out.
  Map<String, String> fixedPairs(Map<String, Object?> request) {
    final Map<String, String> pairs = <String, String>{};
    final Set<String> unsaid = <String>{};
    for (final _Mark mark in marks) {
      for (int index = 0; index < mark.values.length; index++) {
        final String value = mark.values[index];
        final Set<String?> said = <String?>{for (final _Source source in mark.sources[index]) source.read(request)};
        if (said.length != 1 || said.single == null || said.single!.trim().isEmpty || unsaid.contains(value) || (pairs.containsKey(value) && pairs[value] != said.single)) {
          unsaid.add(value);
          pairs.remove(value);
          continue;
        }
        pairs[value] = said.single!;
      }
    }
    return pairs;
  }

  /// The stretches of the page that hold a mark: each top-level element
  /// with one, and each marked piece of the decor layer.
  List<(int, int)> markedStretches() => <(int, int)>{
        for (final _Mark mark in marks)
          if (mark.piece != null)
            (mark.start, _pieceEnd(html, mark.start))
          else if (mark.block >= 0)
            (blocks[mark.block].$1, blocks[mark.block].$2),
      }.toList();
}

const Set<String> _voids = <String>{'img', 'br', 'input', 'hr', 'meta', 'link', 'wbr', 'source', 'area', 'col', 'embed'};

int _pieceEnd(String html, int start) {
  final int open = html.indexOf('>', start) + 1;
  return html.startsWith('</i>', open) ? open + 4 : open;
}

class _Mark {
  _Mark(this.start, this.end, this.values, this.sources);
  final int start, end;
  final List<String> values;
  final List<List<_Source>> sources;
  int block = -1;
  String? piece;
}

List<String> _markValues(String tag) {
  final List<String> values = <String>[];
  for (final RegExpMatch mark in RegExp(r'\sdata-dv-data(?:-name)?="([^"]*)"').allMatches(tag)) {
    try {
      final Object? decoded = jsonDecode(_entities(mark.group(1)!));
      if (decoded is List) values.addAll(<String>[for (final Object? value in decoded) '$value']);
    } on FormatException {
      values.add(_entities(mark.group(1)!));
    }
  }
  return values;
}

/// [parsed]'s [list] laid out with the request's items, each row saying its
/// own item's values; null when the page does not show that list one item a
/// row, or the request's answers do not have it.
String? _alignList(_Page parsed, String list, _Answers samples, Map<String, Object?> request) {
  final String html = parsed.html;
  // Which item each marked element and piece says.
  final Map<int, List<_Mark>> blockMarks = <int, List<_Mark>>{};
  final Map<int, List<_Mark>> pieceMarks = <int, List<_Mark>>{};
  _Source? anySource;
  for (final _Mark mark in parsed.marks) {
    final int? item = parsed.itemOf(mark, list);
    if (item == null) continue;
    anySource ??= mark.sources
        .expand((List<_Source> sources) => sources)
        .firstWhere((_Source source) => source.item?.$1 == list);
    (mark.piece != null ? pieceMarks : blockMarks).putIfAbsent(item, () => <_Mark>[]).add(mark);
  }
  if (anySource == null) return html;
  final int? had = _count(list, anySource, samples.json);
  final int? want = _count(list, anySource, request);
  if (had == null || want == null || had == 0) return null;
  // Every item shown, or the page shows a part of the list and the request's
  // rows cannot be counted from it.
  for (int item = 0; item < had; item++) {
    if (!blockMarks.containsKey(item) && !pieceMarks.containsKey(item)) return null;
  }
  // A row is what every item has: an element of the same kind saying the
  // same fields. An element only one item has ("From ₦35,000 a night", the
  // first room's price) is not a row; it is said like any other value.
  Map<String, int> kinds(int item) {
    final Map<String, int> counted = <String, int>{};
    for (final int block in <int>{for (final _Mark mark in blockMarks[item] ?? const <_Mark>[]) mark.block}) {
      if (block < 0) continue;
      final String kind = parsed.blocks[block].$3;
      final String signature = <String>{
        for (final _Mark mark in blockMarks[item]!)
          if (mark.block == block) parsed.signature(mark, list, kind),
      }.join('+');
      counted[signature] = (counted[signature] ?? 0) + 1;
    }
    return counted;
  }

  final Map<String, int> common = kinds(0);
  for (int item = 1; item < had; item++) {
    final Map<String, int> here = kinds(item);
    common.removeWhere((String kind, int count) => here[kind] != count);
  }
  if (common.isEmpty) return null;
  final List<_Row> rows = <_Row>[];
  final List<List<int>> rowBlocks = <List<int>>[];
  for (int item = 0; item < had; item++) {
    final List<int> mine = <int>[];
    for (final int block in <int>{for (final _Mark mark in blockMarks[item]!) mark.block}.toList()..sort()) {
      if (block < 0) continue;
      final String signature = <String>{
        for (final _Mark mark in blockMarks[item]!)
          if (mark.block == block) parsed.signature(mark, list, parsed.blocks[block].$3),
      }.join('+');
      if (common.containsKey(signature)) mine.add(block);
    }
    // One stretch of the page, after the item before it.
    for (int index = 1; index < mine.length; index++) {
      if (mine[index] != mine[index - 1] + 1) return null;
    }
    if (rows.isNotEmpty && parsed.blocks[mine.first].$1 < rows.last.end) return null;
    rowBlocks.add(mine);
    final int start = parsed.blocks[mine.first].$1, end = parsed.blocks[mine.last].$2;
    rows.add(_Row(start, end, <String>[for (final RegExpMatch id in _idAttribute.allMatches(html.substring(start, end))) id.group(1)!], const <String, String>{}));
  }
  // Each row's pieces: the ones painting its words, and the ones drawn
  // around it (its card, its picture), by where they are.
  final Map<int, List<(String, int, int)>> pieces = <int, List<(String, int, int)>>{};
  for (int item = 0; item < had; item++) {
    for (final _Mark mark in pieceMarks[item] ?? const <_Mark>[]) {
      pieces.putIfAbsent(item, () => <(String, int, int)>[]).add((mark.piece!, mark.start, _pieceEnd(html, mark.start)));
    }
  }
  final _Geometry geometry = _Geometry(html);
  final List<_Box?> around = <_Box?>[
    for (int item = 0; item < had; item++)
      geometry.union(<String>[...rows[item].ids, for (final (String id, int _, int _) in pieces[item] ?? const <(String, int, int)>[]) id]),
  ];
  final Set<String> taken = <String>{for (final List<(String, int, int)> list in pieces.values) for (final (String id, int _, int _) in list) id};
  for (final RegExpMatch piece in RegExp(r'<(?:i|img)\s[^>]*?\bid="(dvp[^"]*)"[^>]*>(?:</i>)?').allMatches(html.substring(0, parsed.layerEnd))) {
    final String id = piece.group(1)!;
    if (taken.contains(id) || piece.group(0)!.contains('data-dv-row=')) continue;
    final _Box? box = geometry.box(id);
    if (box == null) continue;
    final List<int> owners = <int>[
      for (int item = 0; item < had; item++)
        if (around[item] case final _Box row when box.holds(row) || row.holds(box)) item,
    ];
    if (owners.length != 1) continue;
    pieces.putIfAbsent(owners.single, () => <(String, int, int)>[]).add((id, piece.start, piece.end));
  }
  for (final List<(String, int, int)> list in pieces.values) {
    list.sort(((String, int, int) a, (String, int, int) b) => a.$2.compareTo(b.$2));
  }

  // Sample to request, for item [from] said as item [to]: the list's fields,
  // and everything else the row says as the page says it.
  final Map<String, String>? fixed = _Page(html, samples).fixedPairsLenient(request);
  Map<String, String>? pairs(int from, int to) {
    final Map<String, String> said = <String, String>{...?fixed};
    for (final _Mark mark in <_Mark>[...?blockMarks[from], ...?pieceMarks[from]]) {
      for (int index = 0; index < mark.values.length; index++) {
        final List<_Source> mine = <_Source>[
          for (final _Source source in mark.sources[index])
            if (source.item case (final String named, final int item, String _) when named == list && item == from) source,
        ];
        if (mine.isEmpty) continue;
        final Set<String?> read = <String?>{for (final _Source source in mine) source.atItem(to).read(request)};
        if (read.length != 1 || read.single == null) return null;
        said[mark.values[index]] = read.single!;
      }
    }
    // Ids and addresses: every text of the item, read in the request's;
    // a text nested deeper in the item (a room's photo ids) too.
    for (final _Source source in samples.strings) {
      final (String, int, String)? item = source.item;
      _Source? there;
      if (item != null && item.$1 == list && item.$2 == from) {
        there = source.atItem(to);
      } else {
        for (int step = 1; step < source.path.length; step++) {
          if (source.path[step] == from && source.path.sublist(0, step).join('/') == list) {
            there = _Source(<Object>[...source.path.sublist(0, step), to, ...source.path.sublist(step + 1)], source.form);
            break;
          }
        }
      }
      if (there == null) continue;
      final String? value = source.read(samples.json);
      final String? read = there.read(request);
      if (value != null && read != null && read.isNotEmpty) said.putIfAbsent(value, () => read);
    }
    return said;
  }

  bool failed = false;
  String rewrite(String markup, int from, int to, {bool css = false}) {
    final Map<String, String>? said = pairs(from, to);
    if (said == null) {
      failed = true;
      return markup;
    }
    return _say(markup, said, css: css);
  }

  final _Fitted? fitted = _layRows(
    html,
    rows,
    pieces,
    want,
    rewrite: rewrite,
    repaint: (String css, int from, int to) => rewrite(css, from, to, css: true),
  );
  if (fitted == null || failed) return null;
  return _withSheet(fitted.html, fitted.css);
}

extension on _Page {
  /// [fixedPairs], leaving out a value that cannot be said here: a row says
  /// it its own way, and what is left is checked once the rows are laid out.
  Map<String, String> fixedPairsLenient(Map<String, Object?> request) {
    final Map<String, String> pairs = <String, String>{};
    for (final _Mark mark in marks) {
      for (int index = 0; index < mark.values.length; index++) {
        final Set<String?> said = <String?>{for (final _Source source in mark.sources[index]) source.read(request)};
        if (said.length == 1 && said.single != null) pairs[mark.values[index]] = said.single!;
      }
    }
    return pairs;
  }
}

/// [markup] saying each sample value of [pairs] as the request's: in its
/// text, its names, its addresses and, with [css], in the words a piece
/// paints. Its marks go: what it says is the request's now.
String _say(String markup, Map<String, String> pairs, {bool css = false}) {
  final List<MapEntry<String, String>> ordered = pairs.entries.toList()
    ..sort((MapEntry<String, String> a, MapEntry<String, String> b) => b.key.length.compareTo(a.key.length));
  String out = _unmarkSaid(markup, pairs);
  if (css) {
    return out.replaceAllMapped(_paintRule, (Match paint) {
      String words = paint.group(2)!;
      for (final MapEntry<String, String> pair in ordered) {
        words = _sayNumber(words.replaceAll(_cssString(pair.key), _cssString(pair.value)), pair.key, pair.value);
      }
      return '#${paint.group(1)}::before{content:"$words"}';
    });
  }
  // Text between tags.
  out = out.replaceAllMapped(RegExp(r'>([^<]+)<'), (Match text) {
    String words = text.group(1)!;
    for (final MapEntry<String, String> pair in ordered) {
      words = _sayNumber(words.replaceAll(_text.convert(pair.key), _text.convert(pair.value)), pair.key, pair.value);
    }
    return '>$words<';
  });
  // Names and addresses.
  return out.replaceAllMapped(RegExp(r'\s(aria-label|title|alt|href|src)="([^"]*)"'), (Match attribute) {
    final String name = attribute.group(1)!;
    String value = attribute.group(2)!;
    for (final MapEntry<String, String> pair in ordered) {
      value = value.replaceAll(_attribute.convert(pair.key), _attribute.convert(pair.value));
      if (name == 'href' || name == 'src') {
        value = value.replaceAll(Uri.encodeComponent(pair.key), Uri.encodeComponent(pair.value));
        value = _sayPhone(value, pair.key, pair.value);
      } else {
        value = _sayNumber(value, pair.key, pair.value);
      }
    }
    if ((name == 'href' || name == 'src') && !_safeAddress(value)) value = '';
    return ' $name="$value"';
  });
}

/// [markup] without the marks (on a run, or on a container's name) whose
/// every value [pairs] says; a mark with a value it does not say stays, so
/// the run or the name is left out.
String _unmarkSaid(String markup, Map<String, String> pairs) => markup.replaceAllMapped(_anyMarkValues, (Match mark) {
      final String raw = _entities(mark.group(1)!);
      Object? values;
      try {
        values = jsonDecode(raw);
      } on FormatException {
        values = <String>[raw];
      }
      final bool said = values is List && values.every((Object? value) => value is String && pairs.containsKey(value));
      return said ? '' : mark.group(0)!;
    });

final RegExp _anyMarkValues = RegExp(r'\sdata-dv-data(?:-name|-src)?="([^"]*)"');

bool _safeAddress(String value) {
  final String address = _entities(value);
  final Uri? uri = Uri.tryParse(address);
  if (uri == null || address.startsWith('//')) return false;
  return !uri.hasScheme || const <String>{'http', 'https', 'mailto', 'tel'}.contains(uri.scheme.toLowerCase());
}

/// [text] with the number [from] (digits only), however it is grouped there
/// (`35,000`), said as [to] grouped the same way.
String _sayNumber(String text, String from, String to) {
  if (!RegExp(r'^\d{4,}$').hasMatch(from) || !RegExp(r'^\d+$').hasMatch(to)) return text;
  final String pattern = from.split('').join(r'[,.   ]?');
  return text.replaceAllMapped(RegExp('(?<!\\d)$pattern(?!\\d)'), (Match match) {
    final String found = match.group(0)!;
    final RegExpMatch? separator = RegExp(r'[,.   ]').firstMatch(found);
    if (separator == null) return to;
    final StringBuffer grouped = StringBuffer();
    for (int index = 0; index < to.length; index++) {
      if (index > 0 && (to.length - index) % 3 == 0) grouped.write(separator.group(0));
      grouped.write(to[index]);
    }
    return grouped.toString();
  });
}

/// [address] with the phone number [from] said as [to], however it writes
/// it: the digits, or the digits without the trunk 0 (`tel:234800...`).
String _sayPhone(String address, String from, String to) {
  if (RegExp(r'\p{L}', unicode: true).hasMatch(from)) return address;
  final String digits = from.replaceAll(RegExp(r'\D'), '');
  final String toDigits = to.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 7 || toDigits.isEmpty) return address;
  final String bare = digits.replaceFirst(RegExp(r'^0+'), '');
  return address.replaceAll(digits, toDigits).replaceAll(bare, toDigits.replaceFirst(RegExp(r'^0+'), ''));
}

/// A box on the page at its narrowest width.
class _Box {
  _Box(this.left, this.top, this.right, this.bottom);
  final double left, top, right, bottom;
  bool holds(_Box other) =>
      left <= other.left + 1 && top <= other.top + 1 && right >= other.right - 1 && bottom >= other.bottom - 1;
}

class _Geometry {
  _Geometry(String html) : rules = _rules(html);
  final List<_Rule> rules;

  _Length? _length(String id, String property) {
    String? found;
    for (final _Rule rule in rules) {
      if (rule.selectors.contains('#$id') && !rule.dark && rule.minWidth == 0) found = rule[property] ?? found;
    }
    return found == null ? null : _Length.parse(found);
  }

  _Box? box(String id) {
    final _Length? left = _length(id, 'left'), top = _length(id, 'top'), width = _length(id, 'width'), height = _length(id, 'height');
    if (left == null || top == null || width == null || height == null) return null;
    double at(_Length length) => length.at(360, 844);
    return _Box(at(left), at(top), at(left) + at(width), at(top) + at(height));
  }

  _Box? union(List<String> ids) {
    _Box? out;
    for (final String id in ids) {
      final _Box? here = box(id);
      if (here == null) continue;
      out = out == null
          ? here
          : _Box(math.min(out.left, here.left), math.min(out.top, here.top), math.max(out.right, here.right), math.max(out.bottom, here.bottom));
    }
    return out;
  }
}
