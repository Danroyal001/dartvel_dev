/// SSR-first in the app's own look: the server-rendered document laid out the
/// way the app's first frame draws the page (`dartvel.web.ssrFirst`).
///
/// The build's capture runs every public route in Chrome and, at each width
/// it lays the document out for, in light and dark, asks the app what it
/// painted (`dvPaintSnapshot` in dartvel_flutter) and reads each link,
/// button and field's box from the semantics host. [dvSsrFirstLayout] keeps
/// the document exactly as it is -- the same headings, links, fields and
/// order, so find, selection, Tab and screen readers read what they read
/// before -- and adds:
///
/// * an id on each run of its text the app paints, and on each link, button
///   and field the capture found a box for;
/// * an `aria-hidden` layer of empty elements for what the app paints that is
///   not the document's text: surfaces, borders, shadows, images, icons and
///   decorative text (as CSS `content`, so nothing is selectable, findable or
///   indexed twice);
/// * one stylesheet that places all of it at its captured box in its
///   captured style. Between two captured widths every box moves linearly
///   (`calc(Apx + Bvw)`); something on screen at one width and not the next
///   switches at the midpoint.
///
/// The stylesheet applies only on a screen, with scripting, before the
/// handover (`html:not([data-dv-app])`; and not for a visitor whose accessibility settings ask for large text or high contrast, `data-dv-plain`, who gets the reading column in those settings), and only in a browser that reads
/// nested CSS. Print, a browser with scripting off, an older browser and the
/// page after the handover all get the reading column as before.
///
/// It runs at build time, into the route's captured HTML, so the static build
/// and the web-server binary serve the same bytes through the one render path
/// (`dvRenderRoutePage`).
library;

import 'dart:convert';
import 'dart:math' as math;

import '../media/image_variants.dart' show dvImageVariantOf;

/// One font file of a family the app draws with: its URL under the web root
/// (from FontManifest.json), and the weight and style it declares.
class DVLayoutFont {
  const DVLayoutFont(this.url, {this.weight, this.style});

  final String url;

  /// Null for a file that declares none: one file for every weight, as a
  /// variable font is.
  final int? weight;
  final String? style;
}

/// The id of the element that ends the first screen of a laid-out document:
/// the SSR-first head holds the first paint until it is parsed.
const String dvFirstScreenId = 'dv-first-screen';

/// The family the engine draws with when a style names none.
const String dvLayoutDefaultFamily = 'Roboto';

const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);
const HtmlEscape _elementText = HtmlEscape(HtmlEscapeMode.element);

/// [html] laid out from [capture]: `{"widths": [{"width", "height", "light",
/// "dark", "controls"}]}`, `light` and `dark` being paint snapshots. [fonts]
/// is FontManifest.json by family. Unchanged when [capture] has no width.
String dvSsrFirstLayout(
  String html,
  Map<String, Object?> capture, {
  Map<String, List<DVLayoutFont>> fonts = const <String, List<DVLayoutFont>>{},
}) {
  final List<_Width> widths = <_Width>[
    for (final Object? entry
        in (capture['widths'] as List<Object?>? ?? const <Object?>[]))
      if (entry is Map) _Width.fromJson(entry.cast<String, Object?>()),
  ]..sort((_Width a, _Width b) => a.width.compareTo(b.width));
  if (widths.isEmpty) return html;
  return _Layout(widths, fonts).run(html);
}

// ---------------------------------------------------------------------------
// The capture.

class _Item {
  _Item(this.json)
    : kind = json['k'] as String? ?? '',
      rect = _rect(json['r']),
      z = (json['z'] as num?)?.toInt() ?? 0,
      scrolls = json['s'] == true;

  final Map<String, Object?> json;
  final String kind;
  final List<double> rect;
  final int z;
  final bool scrolls;
  _Item? dark;

  /// The same item in the capture at a second screen height, when there is
  /// one: how far it moves and grows with the screen's height.
  _Item? tall;

  /// Where it is in the capture with a module switched off, by module:
  /// what the app lays out once that module's contribution is gone.
  final Map<String, List<double>> off = <String, List<double>>{};
  bool used = false;

  String get text => json['text'] as String? ?? '';
  String get norm => _norm(text);
  List<Map<String, Object?>> get runs => <Map<String, Object?>>[
    for (final Object? run
        in (json['runs'] as List<Object?>? ?? const <Object?>[]))
      if (run is Map) run.cast<String, Object?>(),
  ];
}

class _Control {
  _Control(Map<String, Object?> json)
    : key = _controlKey(
        json['k'] as String? ?? '',
        json['href'] as String?,
        json['name'] as String?,
      ),
      rect = _rect(json['r']),
      module = json['k'] == 'm' ? json['name'] as String? : json['m'] as String?,
      row = json['k'] == 'w' ? json['name'] as String? : null;

  /// For a module's contribution (`k: m`, a card or a record section, or a
  /// link it added, `m`): the module. Its box marks what is painted inside it.
  final String? module;

  /// For a row of a list whose length changes by request (`k: w`,
  /// `DVModifier.pageRow`): the list. Its box marks what is painted inside
  /// it with the list and the row's index.
  final String? row;

  /// Its box in the capture with a module switched off, by module.
  final Map<String, List<double>> off = <String, List<double>>{};

  final String key;
  final List<double> rect;

  /// Its box at the second screen height.
  List<double>? tall;
  bool used = false;
}

String _controlKey(String kind, String? href, String? name) => switch (kind) {
  'a' => 'a|${href ?? ''}|${_norm(name ?? '')}',
  'b' => 'b|${_norm(name ?? '')}',
  'f' => 'f|${_norm(name ?? '')}',
  'r' => 'r|',
  _ => '?|',
};

List<double> _rect(Object? value) {
  final List<Object?> list = value is List
      ? value
      : const <Object?>[0, 0, 0, 0];
  return <double>[
    for (int index = 0; index < 4; index++)
      index < list.length && list[index] is num
          ? (list[index]! as num).toDouble()
          : 0,
  ];
}

class _Width {
  _Width(this.width, this.height, this.items, this.controls,
      [this.tallHeight, this.region, this.tallRegion, this.offHeights = const <String, double>{}]);

  factory _Width.fromJson(Map<String, Object?> json) {
    List<_Item> itemsOf(Object? snapshot) => <_Item>[
      if (snapshot is Map)
        for (final Object? item
            in (snapshot['items'] as List<Object?>? ?? const <Object?>[]))
          if (item is Map) _Item(item.cast<String, Object?>()),
    ];
    final List<double>? region =
        _regionOf(json['light'] is Map ? (json['light']! as Map)['pg'] : null);
    final List<_Item> light = _withBands(itemsOf(json['light']), region);
    final List<_Item> dark = _withBands(itemsOf(json['dark']), region);
    // Each dark item is the light one at the same place: layout does not
    // change with the scheme, colours and pictures do.
    final Map<String, List<_Item>> byPlace = <String, List<_Item>>{};
    for (final _Item item in dark) {
      byPlace.putIfAbsent(_place(item), () => <_Item>[]).add(item);
    }
    for (final _Item item in light) {
      final List<_Item>? same = byPlace[_place(item)];
      if (same != null && same.isNotEmpty) item.dark = same.removeAt(0);
    }
    final List<_Control> controls = <_Control>[
      for (final Object? control
          in (json['controls'] as List<Object?>? ?? const <Object?>[]))
        if (control is Map) _Control(control.cast<String, Object?>()),
    ];
    final double height = (json['height'] as num?)?.toDouble() ?? 0;
    // The same width at a second screen height (light only: the layout does
    // not change with the scheme). Each item and control is paired with its
    // own by what it is and its place among its kind, and only when it is
    // as wide there: a lazy list that built another row or a layout that
    // switched is left as it is at the first height.
    double? tallHeight;
    List<double>? tallRegion;
    final Object? tall = json['tall'];
    if (tall is Map && tall['height'] is num) {
      final double second = (tall['height']! as num).toDouble();
      if ((second - height).abs() >= 1) {
        tallHeight = second;
        tallRegion = _regionOf(tall['pg']);
        final Map<String, List<_Item>> byKind = <String, List<_Item>>{};
        for (final _Item other in _withBands(<_Item>[
          for (final Object? item
              in (tall['items'] as List<Object?>? ?? const <Object?>[]))
            if (item is Map) _Item(item.cast<String, Object?>()),
        ], tallRegion ?? region)) {
          byKind.putIfAbsent(_identity(other), () => <_Item>[]).add(other);
        }
        final Map<String, int> seen = <String, int>{};
        for (final _Item item in light) {
          final String key = _identity(item);
          final int index = seen[key] = (seen[key] ?? -1) + 1;
          final List<_Item>? same = byKind[key];
          if (same == null || index >= same.length) continue;
          final _Item other = same[index];
          if ((other.rect[0] - item.rect[0]).abs() < 1 &&
              (other.rect[2] - item.rect[2]).abs() < 1) {
            item.tall = other;
          }
        }
        final Map<String, List<List<double>>> controlsByKey =
            <String, List<List<double>>>{};
        for (final Object? control
            in (tall['controls'] as List<Object?>? ?? const <Object?>[])) {
          if (control is! Map) continue;
          final _Control other = _Control(control.cast<String, Object?>());
          controlsByKey.putIfAbsent(other.key, () => <List<double>>[]).add(other.rect);
        }
        final Map<String, int> seenControls = <String, int>{};
        for (final _Control control in controls) {
          final int index = seenControls[control.key] =
              (seenControls[control.key] ?? -1) + 1;
          final List<List<double>>? same = controlsByKey[control.key];
          if (same == null || index >= same.length) continue;
          if ((same[index][0] - control.rect[0]).abs() < 1 &&
              (same[index][2] - control.rect[2]).abs() < 1) {
            control.tall = same[index];
          }
        }
      }
    }
    // The same width with each module that contributed to the page switched
    // off, and each set of them read together (`off: {"blog gallery": ...}`,
    // light, first height): where the app lays out what is left. Each item
    // and control outside those modules' contribution is paired with its own
    // by what it is and its place among its kind, as at the second height,
    // and only when it is the same size there.
    final Map<String, double> offHeights = <String, double>{};
    final Object? off = json['off'];
    if (off is Map) {
      for (final MapEntry<Object?, Object?> entry in off.entries) {
        final Object? id = entry.key, snapshot = entry.value;
        if (id is! String || snapshot is! Map) continue;
        final List<String> modules = id.split(' ');
        if (modules.any((String module) => !_moduleId.hasMatch(module)) || _offKey(modules) != id) continue;
        final List<List<double>> boxes = <List<double>>[
          for (final _Control control in controls)
            if (modules.contains(control.module)) control.rect,
        ];
        bool inModule(List<double> rect) => boxes.any((List<double> box) => _inside(rect, box));
        final List<_Item> others = _withBands(<_Item>[
          for (final Object? item in (snapshot['items'] as List<Object?>? ?? const <Object?>[]))
            if (item is Map) _Item(item.cast<String, Object?>()),
        ], region);
        final Map<String, List<_Item>> byKind = <String, List<_Item>>{};
        for (final _Item other in others) {
          byKind.putIfAbsent(_identity(other), () => <_Item>[]).add(other);
        }
        final Map<String, int> seen = <String, int>{};
        for (final _Item item in light) {
          if (inModule(item.rect)) continue;
          final String key = _identity(item);
          final int index = seen[key] = (seen[key] ?? -1) + 1;
          final List<_Item>? same = byKind[key];
          if (same == null || index >= same.length) continue;
          final _Item other = same[index];
          if ((other.rect[2] - item.rect[2]).abs() < 1 && (other.rect[3] - item.rect[3]).abs() < 1) {
            item.off[id] = other.rect;
          }
        }
        final Map<String, List<List<double>>> controlsByKey = <String, List<List<double>>>{};
        for (final Object? control in (snapshot['controls'] as List<Object?>? ?? const <Object?>[])) {
          if (control is! Map) continue;
          final _Control other = _Control(control.cast<String, Object?>());
          controlsByKey.putIfAbsent(other.key, () => <List<double>>[]).add(other.rect);
        }
        final Map<String, int> seenControls = <String, int>{};
        for (final _Control control in controls) {
          if (modules.contains(control.module)) continue;
          final int index = seenControls[control.key] = (seenControls[control.key] ?? -1) + 1;
          final List<List<double>>? same = controlsByKey[control.key];
          if (same == null || index >= same.length) continue;
          if ((same[index][2] - control.rect[2]).abs() < 1 && (same[index][3] - control.rect[3]).abs() < 1) {
            control.off[id] = same[index];
          }
        }
        final double inset = _inset(height, region);
        double bottom = height;
        for (final _Item other in others) {
          if (other.scrolls) bottom = math.max(bottom, other.rect[1] + other.rect[3] + inset);
        }
        offHeights[id] = bottom;
      }
    }
    return _Width(
      (json['width'] as num?)?.toDouble() ?? 0,
      height,
      light,
      controls,
      tallHeight,
      region,
      tallRegion,
      offHeights,
    );
  }

  /// The scroll height with each module, or set of modules, read off
  /// switched off, by [_offKey].
  final Map<String, double> offHeights;

  final double width;
  final double height;
  final List<_Item> items;
  final List<_Control> controls;

  /// The second screen height the width was captured at, if any.
  final double? tallHeight;

  /// The region of the screen the app scrolls the page in (`pg`), as
  /// `[left, top, width, height]`; null when the capture does not say. What
  /// is pinned outside it (a header above, a bar below, a rail beside) is
  /// never under anything that scrolls: the region clips what it scrolls.
  final List<double>? region;

  /// The same region at the second screen height.
  final List<double>? tallRegion;

  /// How much of the screen is pinned below the region: a bottom bar, the
  /// safe area under it. The app's scroll ends with the page's last row
  /// above it, so the document's does too.
  double get endInset => _inset(height, region);

  /// [endInset] at the second screen height.
  double get tallEndInset => _inset(tallHeight ?? height, tallRegion ?? region);

  static double _inset(double screen, List<double>? region) =>
      region == null ? 0 : math.max(0, screen - (region[1] + region[3]));

  /// Whether [rect] lies outside the region, not overlapping it anywhere.
  bool outsideRegion(List<double> rect) {
    final List<double>? area = region;
    if (area == null) return false;
    const double slack = 0.5;
    return rect[0] + rect[2] <= area[0] + slack ||
        rect[0] >= area[0] + area[2] - slack ||
        rect[1] + rect[3] <= area[1] + slack ||
        rect[1] >= area[1] + area[3] - slack;
  }

  int get topZ =>
      items.fold<int>(0, (int top, _Item item) => math.max(top, item.z));
}

/// [items] with the bands of each pinned background outside [region].
///
/// In the app the region the page scrolls in clips the page, so what shows
/// outside it -- behind a translucent header (sigmadev.digital's is 96%
/// white), around a header's words where it has no surface of its own, under
/// a bar -- is only what is pinned there: the backgrounds. In the document
/// the page scrolls under that chrome. Each pinned background that reaches
/// outside the region (a solid colour, the screen's background) is drawn
/// again on each band outside it, at its own place in the paint order; those
/// copies are outside the region, so they are stacked over the page that
/// scrolls under them and under the chrome painted after them, and what
/// shows there is what the app shows.
List<_Item> _withBands(List<_Item> items, List<double>? region) {
  if (region == null) return items;
  final double left = region[0], top = region[1];
  final double right = region[0] + region[2], bottom = region[1] + region[3];
  final List<_Item> bands = <_Item>[];
  for (final _Item item in items) {
    final Map<String, Object?> json = item.json;
    if (item.kind != 'b' || item.scrolls || json['bg'] is! String) continue;
    if (json['g'] != null || json['shape'] != null) continue;
    List<double> box = item.rect;
    final Object? clip = json['cl'];
    if (clip is List && clip.length == 4 && clip.every((Object? v) => v is num)) {
      final List<double> cut = <double>[for (final Object? v in clip) (v! as num).toDouble()];
      box = <double>[cut[0], cut[1], cut[2] - cut[0], cut[3] - cut[1]];
    }
    final double x0 = box[0], y0 = box[1], x1 = box[0] + box[2], y1 = box[1] + box[3];
    // Only a background the page scrolls over: one that overlaps the region.
    if (x1 <= left + 0.5 || x0 >= right - 0.5 || y1 <= top + 0.5 || y0 >= bottom - 0.5) continue;
    final double middleTop = math.max(y0, top), middleBottom = math.min(y1, bottom);
    for (final List<double> band in <List<double>>[
      <double>[x0, y0, box[2], top - y0],
      <double>[x0, bottom, box[2], y1 - bottom],
      <double>[x0, middleTop, left - x0, middleBottom - middleTop],
      <double>[right, middleTop, x1 - right, middleBottom - middleTop],
    ]) {
      if (band[2] < 0.5 || band[3] < 0.5) continue;
      bands.add(_Item(<String, Object?>{
        'k': 'b',
        'r': <double>[for (final double v in band) (v * 100).roundToDouble() / 100],
        'z': item.z,
        's': false,
        'bg': json['bg'],
        if (json['op'] != null) 'op': json['op'],
      }));
    }
  }
  return bands.isEmpty ? items : <_Item>[...items, ...bands];
}

/// A captured region `[left, top, width, height]`, or null.
List<double>? _regionOf(Object? value) {
  if (value is! List || value.length != 4 || value.any((Object? v) => v is! num)) return null;
  return <double>[for (final Object? v in value) (v! as num).toDouble()];
}

/// A module id the stylesheet can name: a CSS custom property and an
/// attribute word.
final RegExp _moduleId = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

/// The key a set of switched-off modules is read under: their ids, sorted,
/// joined by a space.
String _offKey(Iterable<String> modules) => (modules.toSet().toList()..sort()).join(' ');

/// Whether [piece] lies inside [box], within a pixel.
bool _inside(List<double> piece, List<double> box) =>
    piece[0] >= box[0] - 1 &&
    piece[1] >= box[1] - 1 &&
    piece[0] + piece[2] <= box[0] + box[2] + 1 &&
    piece[1] + piece[3] <= box[1] + box[3] + 1;

/// What an item is, apart from where: paired across screen heights by it.
String _identity(_Item item) => switch (item.kind) {
  't' => 't|${item.text}',
  'b' => 'b|${item.json['bg']}|${item.json['g']}|${item.json['bd']}',
  'i' => 'i|${item.json['src']}',
  _ => '${item.kind}|',
};

String _place(_Item item) =>
    '${item.kind}|${item.rect.map((double v) => v.round()).join(',')}|${item.kind == 't' ? item.text : ''}';

// ---------------------------------------------------------------------------
// The document.

/// One token of the document: a tag, a comment or a run of text.
class _Token {
  _Token(this.source, {required this.isTag});
  String source;
  final bool isTag;
  String? name;
  bool closing = false;

  /// What replaces a text token: the same text, with its runs wrapped.
  String? replacement;

  /// Written right after the token: the words a control paints that are
  /// not its name (see [_Layout._adoptPaintedWords]).
  String? after;
}

final RegExp _tokens = RegExp(r'<!--.*?-->|<[^>]*>', dotAll: true);
final RegExp _tagName = RegExp(r'^<(/?)([A-Za-z][A-Za-z0-9-]*)');
const Set<String> _void = <String>{
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'source',
  'track',
  'wbr',
};
const Set<String> _rawText = <String>{
  'style',
  'script',
  'textarea',
  'title',
  'option',
};

String? _attr(String tag, String name) {
  final RegExpMatch? match = RegExp('\\s$name="([^"]*)"').firstMatch(tag);
  return match == null ? null : _unescape(match.group(1)!);
}

String _withAttr(String tag, String name, String value) {
  final int at = _tagName.firstMatch(tag)!.end;
  return '${tag.substring(0, at)} $name="${_attribute.convert(value)}"${tag.substring(at)}';
}

String _unescape(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&#x2F;', '/')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&');

String _norm(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

final RegExp _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// A text node: where it is, its raw text, the control it sits in.
class _TextNode {
  _TextNode(
    this.token,
    this.raw,
    this.control, {
    this.slotOpen,
    this.slotClose,
  });
  final _Token token;
  final String raw;
  final _Element? control;

  /// A slot (`<span data-dv-slot>`) is wrapped whole, from outside, so the
  /// server can still fill it.
  final _Token? slotOpen;
  final _Token? slotClose;

  late final String norm;
  late final List<int> normToRaw;

  /// The block it is in: h1 to h6, p, li or a (a link), for the theme the
  /// build works out (see [dvSsrFirstTheme]).
  String? block;

  /// The runs: ranges of [norm] and the node id of each.
  final List<_Segment> segments = <_Segment>[];
}

class _Segment {
  _Segment(this.start, this.end);
  final int start;
  final int end;
  late _Node node;
}

/// A positioned element: a run of text, a control, a piece of the layer.
class _Node {
  _Node(this.id, this.kind);
  final String id;

  /// 'run', 'sub', 'control', 'box', 'image', 'decor', 'field'.
  final String kind;

  /// Per width: the item it shows (runs and layer pieces).
  final Map<int, _Item> items = <int, _Item>{};

  /// Per width: its box (controls).
  final Map<int, List<double>> boxes = <int, List<double>>{};

  /// Per width: its box at the second screen height (controls).
  final Map<int, List<double>> tallBoxes = <int, List<double>>{};

  /// Per width: its box with a module switched off, by module (controls).
  final Map<int, Map<String, List<double>>> offBoxes = <int, Map<String, List<double>>>{};
  _Node? container;

  /// A control the semantics host reported a box for at some width.
  bool captured = false;
  int subIndex = 0;
  int controlZ = 0;

  /// Per width: a field's inner padding, left and right, where the app
  /// starts its text.
  final Map<int, (double, double)> pads = <int, (double, double)>{};

  /// Per width: a multi-line field's inner padding, top and bottom, where
  /// the app starts its first line. A one-line input centres its line as the
  /// app does, so it has none.
  final Map<int, (double, double)> verticalPads = <int, (double, double)>{};

  /// Per width: the hint the app paints in an empty field, which the
  /// document's field shows as its placeholder.
  final Map<int, _Item> hints = <int, _Item>{};

  /// In the line of a sentence placed as one block: a link, or its words,
  /// that flows with the sentence's text rather than sitting at a box of
  /// its own. Styled in place, never positioned.
  bool inline = false;
}

class _Element {
  _Element(this.node);
  final _Node node;
}

/// A paragraph of the document with links in its line (`<p>words <a>link</a>
/// words</p>`): what the build writes for a sentence the app lays out with
/// DVWidgetSpan. The app paints its words as one paragraph with a gap for
/// each link, and each link's words in that gap; the document's paragraph is
/// placed as that one block, its links flowing in it.
class _Sentence {
  _Sentence(this.open, this.close, this.words, this.links, this.container);
  final _Token open;
  final _Token close;

  /// Its own text nodes, outside its links, in order.
  final List<_TextNode> words;

  /// Its links.
  final List<_Node> links;

  /// What the paragraph itself sits in.
  final _Node? container;
  _Node? node;
}

/// A paragraph holds no block of its own; one of these inside it means it is
/// not a single line of text.
const Set<String> _blocks = <String>{
  'address', 'article', 'aside', 'blockquote', 'button', 'details', 'div',
  'dl', 'fieldset', 'figure', 'footer', 'form', 'h1', 'h2', 'h3', 'h4', 'h5',
  'h6', 'header', 'hr', 'iframe', 'img', 'input', 'li', 'main', 'nav', 'ol',
  'p', 'pre', 'section', 'select', 'table', 'textarea', 'ul', 'video', 'audio',
};

String _stripped(String text) => text.replaceAll(RegExp(r'\s+'), '');

class _Layout {
  _Layout(this.widths, this.fonts);

  final List<_Width> widths;
  final Map<String, List<DVLayoutFont>> fonts;
  final List<_Node> runs = <_Node>[];
  final List<_Node> controls = <_Node>[];
  final List<_Node> layer = <_Node>[];
  final Set<String> families = <String>{};

  /// The families some text is painted in that is not an icon: anything
  /// outside the private use areas. A family only ever painted with icons
  /// is an icon font.
  final Set<String> _readableFamilies = <String>{};
  int _ids = 0;

  /// The lowest z-index of anything painted inside a link or field, at any
  /// width; null when no control holds anything painted.
  int? _firstControlContentZ;

  /// What lifts a pinned piece above every control: one past the highest.
  int _lift = 0;

  String run(String html) {
    final List<_Token> tokens = <_Token>[];
    int cursor = 0;
    for (final RegExpMatch match in _tokens.allMatches(html)) {
      if (match.start > cursor) {
        tokens.add(_Token(html.substring(cursor, match.start), isTag: false));
      }
      final _Token tag = _Token(match.group(0)!, isTag: true);
      final RegExpMatch? name = _tagName.firstMatch(tag.source);
      if (name != null) {
        tag.closing = name.group(1) == '/';
        tag.name = name.group(2)!.toLowerCase();
      }
      tokens.add(tag);
      cursor = match.end;
    }
    if (cursor < html.length) {
      tokens.add(_Token(html.substring(cursor), isTag: false));
    }

    final List<_TextNode> all = _readDocument(tokens);
    _texts = all;
    _assignControlBoxes();
    _fillFields();
    // A sentence placed as one block takes its own words out of the
    // piece-by-piece matching: they are its text, in its line.
    final Set<_TextNode> inSentences = _matchSentences(_findSentences(tokens, all));
    final List<_TextNode> texts = <_TextNode>[
      for (final _TextNode text in all)
        if (!inSentences.contains(text)) text,
    ];
    _matchText(texts);
    _adoptPaintedWords();
    _growCutBoxes();
    for (final _Node run in runs) {
      if (run.container?.inline ?? false) run.inline = true;
    }
    _matchControls();
    _markReaderControls();
    _buildLayer();
    _markModulePieces();
    _markRowPieces();
    _wrapText(texts);
    _wrapSentences();

    final StringBuffer body = StringBuffer();
    for (final _Token token in tokens) {
      body.write(token.replacement ?? token.source);
      if (token.after != null) body.write(token.after);
    }
    final (String first, String rest) = _css();
    // What is below the fold is placed by a second stylesheet after the
    // document, so the first screen paints without waiting for it. The
    // marker between them ends the first screen: the SSR-first head holds
    // the first paint until it is parsed (dvSsrFirstHead), so the first frame
    // is the first screen in place, never the bare canvas or half of it.
    return '<div class="dvl"><style class="dvl-style">$first</style>'
        '${_layerHtml()}$body<i id="$dvFirstScreenId" aria-hidden="true" hidden></i>'
        '${rest.isEmpty ? '' : '<style class="dvl-style">$rest</style>'}</div>';
  }

  // -- Reading the document.

  final List<(_Node node, String key, _Token token)> _docControls =
      <(_Node, String, _Token)>[];

  /// Each `<textarea>` the document leaves empty.
  final Set<_Token> _emptyTextareas = <_Token>{};

  List<_TextNode> _readDocument(List<_Token> tokens) {
    final List<_TextNode> texts = <_TextNode>[];
    final List<(String name, _Element? control)> stack =
        <(String, _Element?)>[];
    String? blockOf() {
      for (int at = stack.length - 1; at >= 0; at--) {
        final String name = stack[at].$1;
        if (name == 'a' || _themeRoles.contains(name)) return name;
      }
      return null;
    }

    String? raw;
    for (int index = 0; index < tokens.length; index++) {
      final _Token token = tokens[index];
      if (raw != null) {
        if (token.isTag && token.closing && token.name == raw) raw = null;
        continue;
      }
      if (!token.isTag) {
        if (token.source.trim().isEmpty) continue;
        texts.add(
          _TextNode(
            token,
            _unescape(token.source),
            stack.isEmpty ? null : stack.last.$2,
          )..block = blockOf(),
        );
        continue;
      }
      final String? name = token.name;
      if (name == null) continue;
      if (token.closing) {
        final int at = stack.lastIndexWhere(
          ((String, _Element?) open) => open.$1 == name,
        );
        if (at >= 0) stack.removeRange(at, stack.length);
        continue;
      }
      if (_rawText.contains(name)) {
        if (name == 'textarea') {
          _control(
            token,
            'f|${_norm(_attr(token.source, 'data-dv-field') ?? '')}',
            'field',
          );
          // Empty in the document: the app's starting text goes in after it.
          if (index + 1 < tokens.length &&
              tokens[index + 1].isTag &&
              tokens[index + 1].closing &&
              tokens[index + 1].name == 'textarea') {
            _emptyTextareas.add(token);
          }
        }
        raw = name;
        continue;
      }
      // A slot: its text is one unit, wrapped from outside.
      if (name == 'span' &&
          token.source.contains('data-dv-slot=') &&
          index + 2 < tokens.length &&
          !tokens[index + 1].isTag &&
          tokens[index + 2].isTag &&
          tokens[index + 2].closing &&
          tokens[index + 2].name == 'span') {
        texts.add(
          _TextNode(
            tokens[index + 1],
            _unescape(tokens[index + 1].source),
            stack.isEmpty ? null : stack.last.$2,
            slotOpen: token,
            slotClose: tokens[index + 2],
          )..block = blockOf(),
        );
        index += 2;
        continue;
      }
      _Element? control = stack.isEmpty ? null : stack.last.$2;
      if (name == 'a' && _attr(token.source, 'href') != null) {
        control = _control(
          token,
          'a|${_attr(token.source, 'href')}|${_norm(_attr(token.source, 'aria-label') ?? '')}',
          'control',
        );
      } else if (name == 'strong' && _attr(token.source, 'role') == 'button') {
        // A button is a Tab stop and takes Enter and Space like the app's:
        // the SSR-first head queues the press for the app's button.
        if (_attr(token.source, 'tabindex') == null) {
          token.source = _withAttr(token.source, 'tabindex', '0');
        }
        control = _control(
          token,
          'b|${_norm(_attr(token.source, 'aria-label') ?? '')}',
          'control',
        );
      } else if (name == 'input' &&
          _attr(token.source, 'data-dv-field') != null) {
        _control(
          token,
          'f|${_norm(_attr(token.source, 'data-dv-field')!)}',
          'field',
        );
      } else if (name == 'button' &&
          (_attr(token.source, 'class') ?? '').contains('dv-reveal')) {
        control = _control(token, 'r|', 'control');
      } else if (const <String>{
        'video',
        'audio',
        'img',
        'iframe',
      }.contains(name)) {
        // Something the document draws by itself that the app draws its own
        // way: kept for readers, hidden from the eye.
        token.replacement = _withClass(token.source, 'dvu');
      }
      if (!_void.contains(name) && !token.source.endsWith('/>')) {
        stack.add((name, control));
      }
    }
    return texts;
  }

  _Element _control(_Token token, String key, String kind) {
    final String? existing = _attr(token.source, 'id');
    final _Node node = _Node(existing ?? 'dva${_ids++}', kind);
    if (existing == null) token.source = _withAttr(token.source, 'id', node.id);
    _docControls.add((node, key, token));
    controls.add(node);
    return _Element(node);
  }

  String _withClass(String tag, String name) {
    final String? existing = _attr(tag, 'class');
    if (existing == null) return _withAttr(tag, 'class', name);
    return tag.replaceFirst(
      'class="${_attribute.convert(existing)}"',
      'class="${_attribute.convert('$existing $name')}"',
    );
  }

  // -- Sentences: a paragraph with links in its line.

  final List<_Sentence> _sentences = <_Sentence>[];

  /// Each `<p>` that is one line of text with links in it: words and links
  /// only, no block inside, at least one link and some words of its own.
  List<_Sentence> _findSentences(List<_Token> tokens, List<_TextNode> texts) {
    final Map<_Token, _TextNode> byToken = <_Token, _TextNode>{
      for (final _TextNode text in texts) text.token: text,
    };
    final Map<_Token, _Node> linkByToken = <_Token, _Node>{
      for (final (_Node node, String key, _Token token) in _docControls)
        if (key.startsWith('a|')) token: node,
    };
    final List<_Sentence> found = <_Sentence>[];
    for (int index = 0; index < tokens.length; index++) {
      final _Token open = tokens[index];
      if (!open.isTag || open.closing || open.name != 'p') continue;
      final List<_TextNode> words = <_TextNode>[];
      final List<_Node> links = <_Node>[];
      final Set<_Node> linkSet = <_Node>{};
      _Token? close;
      bool plain = true;
      int end = index + 1;
      for (; end < tokens.length; end++) {
        final _Token token = tokens[end];
        if (token.isTag) {
          if (token.name == 'p') {
            if (token.closing) close = token;
            break;
          }
          if (_blocks.contains(token.name) ||
              token.source.contains('data-dv-slot=')) {
            plain = false;
          }
          final _Node? link = linkByToken[token];
          if (link != null) {
            links.add(link);
            linkSet.add(link);
          }
          continue;
        }
        final _TextNode? text = byToken[token];
        if (text == null) continue;
        if (text.control != null && linkSet.contains(text.control!.node)) continue;
        words.add(text);
      }
      index = end - 1;
      if (close == null || !plain || links.isEmpty || words.isEmpty) continue;
      found.add(_Sentence(open, close, words, links, words.first.control?.node));
    }
    return found;
  }

  /// Each sentence the app paints as one paragraph at some width: the
  /// painted words are the sentence's own, its links being gaps in them
  /// (placeholders) or runs of them. Returns the text nodes the matched
  /// sentences hold.
  Set<_TextNode> _matchSentences(List<_Sentence> sentences) {
    final Set<_TextNode> held = <_TextNode>{};
    for (final _Sentence sentence in sentences) {
      final String own = _stripped(
        sentence.words.map((_TextNode text) => text.raw).join(),
      );
      if (own.isEmpty) continue;
      final _Node node = _Node('dvr${_ids++}', 'run')
        ..container = sentence.container;
      for (int w = 0; w < widths.length; w++) {
        for (final _Item item in widths[w].items) {
          if (item.used || item.kind != 't') continue;
          if (_stripped(item.text) != own) continue;
          node.items[w] = item;
          item.used = true;
          break;
        }
      }
      if (node.items.isEmpty) continue;
      sentence.node = node;
      runs.add(node);
      _sentences.add(sentence);
      held.addAll(sentence.words);
      for (final _Node link in sentence.links) {
        link.inline = true;
      }
    }
    return held;
  }

  /// Each matched sentence wrapped in its run, and each stretch of its words
  /// styled unlike its first run in a span of its own, as [_subRuns] does
  /// for a paragraph with no links.
  void _wrapSentences() {
    for (final _Sentence sentence in _sentences) {
      final _Node node = sentence.node!;
      sentence.open.replacement = '${sentence.open.source}<span id="${node.id}">';
      sentence.close.replacement = '</span>${sentence.close.source}';
      final List<Map<String, Object?>> styles = node.items.values.first.runs;
      // Which run each visible character of the painted words is in: the
      // sentence's words are those characters in order, whatever the spaces.
      final List<int> owner = <int>[
        for (int run = 0; run < styles.length; run++)
          for (final String char in (styles[run]['t'] as String? ?? '').split(''))
            if (char.trim().isNotEmpty) run,
      ];
      final String base = styles.isEmpty ? '' : _inlineStyle(styles.first);
      final Map<int, int> uses = <int, int>{};
      int at = 0;
      for (final _TextNode text in sentence.words) {
        final StringBuffer out = StringBuffer();
        int? open;
        int run = 0;
        bool styled = false;
        for (int index = 0; index < text.raw.length; index++) {
          final String char = text.raw[index];
          if (char.trim().isNotEmpty && at < owner.length) run = owner[at++];
          final bool differs = run > 0 && run < styles.length && _inlineStyle(styles[run]) != base;
          final int? want = differs ? run : null;
          if (want != open) {
            if (open != null) out.write('</span>');
            if (want != null) {
              final int use = uses[want] = (uses[want] ?? -1) + 1;
              final _Node sub = _Node('${node.id}-$want${use == 0 ? '' : 'x$use'}', 'sub')
                ..container = node
                ..subIndex = want;
              sub.items.addAll(node.items);
              runs.add(sub);
              out.write('<span id="${sub.id}">');
              styled = true;
            }
            open = want;
          }
          out.write(_elementText.convert(char));
        }
        if (open != null) out.write('</span>');
        if (styled) text.token.replacement = out.toString();
      }
    }
  }

  // -- Matching the document's text to the painted paragraphs.

  void _matchText(List<_TextNode> texts) {
    for (final _TextNode text in texts) {
      final StringBuffer norm = StringBuffer();
      final List<int> map = <int>[];
      bool space = true;
      for (int index = 0; index < text.raw.length; index++) {
        final String char = text.raw[index];
        if (RegExp(r'\s').hasMatch(char)) {
          if (!space) {
            norm.write(' ');
            map.add(index);
          }
          space = true;
        } else {
          norm.write(char);
          map.add(index);
          space = false;
        }
      }
      String value = norm.toString();
      if (value.endsWith(' ')) {
        value = value.substring(0, value.length - 1);
        map.removeLast();
      }
      text
        ..norm = value
        ..normToRaw = map;
    }

    // Each width on its own: which painted paragraph each piece of each text
    // node is, in document order, each paragraph used once.
    final List<List<List<(int, int, _Item)>>> perWidth =
        <List<List<(int, int, _Item)>>>[];
    for (final _Width width in widths) {
      final Map<String, List<_Item>> queues = <String, List<_Item>>{};
      for (final _Item item in width.items) {
        // A paragraph, or selectable text (an editable no field took: a code
        // sample drawn with SelectableText), which is the document's own
        // text as much as a paragraph is.
        if (item.used || (item.kind != 't' && item.kind != 'e') || item.norm.isEmpty) continue;
        queues.putIfAbsent(item.norm, () => <_Item>[]).add(item);
      }
      final List<String> keys = queues.keys.toList()
        ..sort((String a, String b) => b.length.compareTo(a.length));
      final int w = perWidth.length;
      final List<List<(int, int, _Item)>> found =
          List<List<(int, int, _Item)>>.generate(texts.length, (_) => <(int, int, _Item)>[]);
      // Text in a control the semantics host found at some width and not at
      // this one (a menu link while the menu is closed) is matched last: the
      // same words painted at this width are more likely something else's,
      // a footer heading's, and taking them first would leave that without
      // its text and the link a Tab stop of no size.
      //
      // The same goes for a control laid out at this width with no text
      // painted in its box: a link below the fold of a panel that scrolls on
      // its own (dartvel.dev's docs menu at 1024 and 1366), which took the
      // footer's "Privacy" for its "Privacy and erasure".
      bool late(_TextNode text) {
        final _Node? control = text.control?.node;
        if (control == null || control.boxes.isEmpty) return false;
        final List<double>? box = _reach(control, w);
        if (box == null) return true;
        for (final _Item item in width.items) {
          if (item.kind != 't') continue;
          if (_inside(item.rect, box)) return false;
        }
        return true;
      }

      // Each control's text, so a paragraph painted in a control's reach
      // with words of that control's own is known to be its.
      final Map<_Node, String> controlWords = <_Node, String>{};
      for (final _TextNode text in texts) {
        final _Node? control = text.control?.node;
        if (control == null || control.boxes[w] == null) continue;
        controlWords[control] = '${controlWords[control] ?? ''} ${text.norm}';
      }

      final List<int> order = <int>[
        for (int index = 0; index < texts.length; index++)
          if (!late(texts[index])) index,
        for (int index = 0; index < texts.length; index++)
          if (late(texts[index])) index,
      ];
      for (final int textIndex in order) {
        final _TextNode text = texts[textIndex];
        final List<(int, int, _Item)> pieces = found[textIndex];
        final String value = text.norm;
        // Text in a control laid out at this width takes only words painted
        // in that control's box. ChopDesk's header link "Sign in to your
        // desk" (painting "Sign in") came first in the document and took the
        // page's heading of the same words, painted far below it: the
        // heading lost its text and the link held a heading in a header-
        // sized box (Dartvel 3.47.12).
        final _Node? ownControl = text.control?.node;
        final List<double>? own = ownControl?.boxes[w];
        final List<double>? reach = ownControl == null ? null : _reach(ownControl, w);
        int pick(List<_Item> queue) {
          if (own == null) {
            if (queue.isEmpty) return -1;
            // Text with no box of its own at this width (a heading) leaves
            // the words painted in a control's reach that are that control's
            // own words to it: sigmadev.digital's section headings took the
            // words of the category links at the top of the page, which have
            // the same words (Dartvel 3.47.14 to 3.47.16). When every
            // candidate is some control's, the first is taken as before.
            for (int index = 0; index < queue.length; index++) {
              if (!_anotherControlsWords(queue[index], controlWords, w)) return index;
            }
            return 0;
          }
          // Overlapping the box, not inside it: the semantics host clips a
          // box to the screen, and a card title painted across the bottom
          // edge is still its link's (EatingToday /recipes at 1024). Then
          // the box's reach past the screen's edge: words painted wholly
          // below the edge of a box cut to a sliver are its own too.
          for (final List<double> box in <List<double>>[own, ?reach]) {
            for (int index = 0; index < queue.length; index++) {
              if (_overlaps(queue[index].rect, box)) return index;
            }
          }
          return -1;
        }

        final List<String> candidates = <String>[
          for (final String key in keys)
            if (value.contains(key) && pick(queues[key]!) >= 0) key,
        ];
        int at = 0;
        while (at < value.length && candidates.isNotEmpty) {
          int bestStart = -1;
          String? best;
          for (final String key in candidates) {
            if (pick(queues[key]!) < 0) continue;
            int from = at;
            while (true) {
              final int hit = value.indexOf(key, from);
              if (hit < 0) break;
              final bool startOk =
                  hit == 0 ||
                  !_wordChar.hasMatch(value[hit - 1]) ||
                  !_wordChar.hasMatch(key[0]);
              final int end = hit + key.length;
              final bool endOk =
                  end == value.length ||
                  !_wordChar.hasMatch(value[end]) ||
                  !_wordChar.hasMatch(key[key.length - 1]);
              if (startOk && endOk) {
                if (bestStart < 0 ||
                    hit < bestStart ||
                    (hit == bestStart && key.length > best!.length)) {
                  bestStart = hit;
                  best = key;
                }
                break;
              }
              from = hit + 1;
            }
          }
          if (best == null) break;
          pieces.add((
            bestStart,
            bestStart + best.length,
            queues[best]!.removeAt(pick(queues[best]!)),
          ));
          at = bestStart + best.length;
        }
      }
      perWidth.add(found);
    }

    // One set of runs per text node, from the width that matched most of it;
    // every width then shows the paragraph it matched to the same piece.
    for (int index = 0; index < texts.length; index++) {
      final _TextNode text = texts[index];
      int bestWidth = -1;
      int bestCovered = 0;
      for (int w = 0; w < widths.length; w++) {
        final int covered = perWidth[w][index].fold<int>(
          0,
          (int sum, (int, int, _Item) p) => sum + p.$2 - p.$1,
        );
        if (covered > bestCovered) {
          bestCovered = covered;
          bestWidth = w;
        }
      }
      if (bestWidth < 0) continue;
      for (final (int start, int end, _Item _) in perWidth[bestWidth][index]) {
        final _Segment segment = _Segment(start, end);
        final _Node node = _Node('dvr${_ids++}', 'run')
          ..container = text.control?.node;
        for (int w = 0; w < widths.length; w++) {
          for (final (int s, int e, _Item item) in perWidth[w][index]) {
            if (s == start && e == end) {
              node.items[w] = item;
              item.used = true;
            }
          }
        }
        segment.node = node;
        text.segments.add(segment);
        runs.add(node);
      }
    }
  }

  /// The words a link or button paints that are not its name, as its own
  /// text.
  ///
  /// A control's name is what the app says it is ("Browse every recipe",
  /// "Set up your restaurant today"); what it paints can be other
  /// words ("Recipes", "Set up your restaurant"). The document holds the
  /// name, hidden from the eye where none of it is painted, and the painted
  /// words were drawn by the aria-hidden layer as CSS content: Ctrl+F found
  /// no link for the words on screen and they could not be selected
  /// (EatingToday's header, ChopDesk's landing page, Dartvel 3.47.12).
  ///
  /// A control takes the words painted inside its box that nothing else
  /// took, as a span of its own -- all of them for one none of whose text
  /// was matched, the rest for one that paints more than its name (a room
  /// card's summary under its name and price, Dartvel 3.50.14) --
  /// (`dvo`, shown only while the document is laid out). It is
  /// `aria-hidden`, so a screen reader still hears the name and nothing
  /// twice; find and selection read it like any other text. Icon glyphs
  /// stay with the layer: they are not words.
  /// Every text node of the document, once [run] has read it.
  List<_TextNode> _texts = const <_TextNode>[];

  final Set<_Node> _paintedOnly = <_Node>{};

  void _adoptPaintedWords() {
    bool words(String text) {
      if (text.trim().isEmpty) return false;
      bool letter = false;
      for (final int rune in text.runes) {
        if (_privateUse(rune) && rune != 0x20) return false;
        if (_readable(rune)) letter = true;
      }
      return letter;
    }

    // A word painted inside a control's own box (not reached past the
    // screen's edge) is that control's, the smallest such box first: a
    // card cut by a phone's screen reaches down over the next card, whose
    // words are the next card's (hotel-dv's rooms, Dartvel 3.50.15).
    _Node? ownerAt(_Item item, int w) {
      _Node? owner;
      double area = double.infinity;
      for (final (_Node other, String _, _Token _) in _docControls) {
        if (other.kind != 'control') continue;
        final List<double>? box = other.boxes[w];
        if (box == null || !_inside(item.rect, box)) continue;
        if (box[2] * box[3] < area) {
          area = box[2] * box[3];
          owner = other;
        }
      }
      return owner;
    }

    for (final (_Node control, String _, _Token token) in _docControls) {
      if (control.kind != 'control' || control.boxes.isEmpty) continue;
      // Each painted paragraph inside the box, by its words and which of
      // those words it is, so the same paragraph is one run at every width.
      final Map<String, _Node> byKey = <String, _Node>{};
      final List<_Node> order = <_Node>[];
      for (int w = 0; w < widths.length; w++) {
        final List<double>? box = _reach(control, w);
        if (box == null) continue;
        final List<_Item> inside = <_Item>[
          for (final _Item item in widths[w].items)
            if (!item.used && item.kind == 't' && words(item.text) && _inside(item.rect, box) &&
                (ownerAt(item, w) ?? control) == control)
              item,
        ]..sort((_Item a, _Item b) => a.rect[1] != b.rect[1]
            ? a.rect[1].compareTo(b.rect[1])
            : a.rect[0].compareTo(b.rect[0]));
        final Map<String, int> seen = <String, int>{};
        for (final _Item item in inside) {
          final int occurrence = seen[item.norm] = (seen[item.norm] ?? -1) + 1;
          final _Node node = byKey.putIfAbsent('${item.norm}#$occurrence', () {
            final _Node created = _Node('dvr${_ids++}', 'run')..container = control;
            order.add(created);
            return created;
          });
          node.items[w] = item;
          item.used = true;
        }
      }
      if (order.isEmpty) continue;
      final StringBuffer spans = StringBuffer();
      for (final _Node node in order) {
        runs.add(node);
        _paintedOnly.add(node);
        spans.write(
          '<span id="${node.id}" class="dvo" aria-hidden="true">'
          '${_elementText.convert(node.items.values.first.text)}</span>',
        );
      }
      token.after = '${token.after ?? ''}$spans';
    }
  }

  // -- A control's box cut by the screen's edge.
  //
  // The semantics host clips a box to the screen. A link on the fold at a
  // phone's width (sigmadev.digital's category links at 360 and 390) came
  // as a sliver 3 px high whose words are painted wholly below it, so they
  // were not inside it, and whatever else had the same words (a section
  // heading further down) took them (Dartvel 3.47.14 to 3.47.16).

  /// [control]'s box at width [w], reaching past each screen edge it is cut
  /// by (the bottom and the right; the capture is taken at the top left) by
  /// the most it is long that way at any width or screen height, or by a
  /// screen when it is never seen whole. Null when it has no box there.
  List<double>? _reach(_Node control, int w) {
    final List<double>? box = control.boxes[w];
    if (box == null) return null;
    final _Width width = widths[w];
    double right = box[0] + box[2];
    double bottom = box[1] + box[3];
    double most(int index, double screen) {
      double longest = 0;
      for (final List<double> other in <List<double>>[...control.boxes.values, ...control.tallBoxes.values]) {
        longest = math.max(longest, other[index]);
      }
      return longest > box[index] + 1 ? longest : screen;
    }

    if (width.width > 0 && right >= width.width - 0.5) right = box[0] + most(2, width.width);
    if (width.height > 0 && bottom >= width.height - 0.5) bottom = box[1] + most(3, width.height);
    if (right == box[0] + box[2] && bottom == box[1] + box[3]) return box;
    return <double>[box[0], box[1], right - box[0], bottom - box[1]];
  }

  /// Whether [rect] lies inside [box] (within a pixel).
  static bool _inside(List<double> rect, List<double> box) =>
      rect[0] >= box[0] - 1 && rect[1] >= box[1] - 1 &&
      rect[0] + rect[2] <= box[0] + box[2] + 1 && rect[1] + rect[3] <= box[1] + box[3] + 1;

  /// Whether [rect] overlaps [box] (within a pixel).
  static bool _overlaps(List<double> rect, List<double> box) =>
      rect[0] < box[0] + box[2] + 1 && rect[0] + rect[2] > box[0] - 1 &&
      rect[1] < box[1] + box[3] + 1 && rect[1] + rect[3] > box[1] - 1;

  /// Whether [item] is painted in the reach of a control at width [w] whose
  /// own text has its words: that control's words, not another text's.
  bool _anotherControlsWords(_Item item, Map<_Node, String> controlWords, int w) {
    final String words = item.norm;
    for (final MapEntry<_Node, String> entry in controlWords.entries) {
      if (!entry.value.contains(words)) continue;
      final List<double>? reach = _reach(entry.key, w);
      if (reach != null && _overlaps(item.rect, reach)) return true;
    }
    return false;
  }

  /// A control's box cut by the screen's edge grows to hold the words it
  /// took, with as much room past them as before them: a link is placed,
  /// focused and pressed where it is painted, not in the sliver above the
  /// fold.
  void _growCutBoxes() {
    for (final (_Node control, String _, _Token _) in _docControls) {
      for (final int w in control.boxes.keys.toList()) {
        final List<double> box = control.boxes[w]!;
        final List<double>? reach = _reach(control, w);
        if (reach == null || identical(reach, box)) continue;
        double right = box[0] + box[2];
        double bottom = box[1] + box[3];
        for (final _Node run in runs) {
          if (run.container != control) continue;
          final List<double>? r = run.items[w]?.rect;
          if (r == null) continue;
          if (reach[2] > box[2]) right = math.max(right, r[0] + r[2] + math.max(0, r[0] - box[0]));
          if (reach[3] > box[3]) bottom = math.max(bottom, r[1] + r[3] + math.max(0, r[1] - box[1]));
        }
        right = math.min(right, reach[0] + reach[2]);
        bottom = math.min(bottom, reach[1] + reach[3]);
        control.boxes[w] = <double>[box[0], box[1], math.max(box[2], right - box[0]), math.max(box[3], bottom - box[1])];
      }
    }
  }

  /// Each control's box at each width, off the semantics host, before the
  /// text is matched.
  void _assignControlBoxes() {
    for (int w = 0; w < widths.length; w++) {
      final Map<String, List<_Control>> captured = <String, List<_Control>>{};
      for (final _Control control in widths[w].controls) {
        captured.putIfAbsent(control.key, () => <_Control>[]).add(control);
      }
      for (final (_Node node, String key, _Token _) in _docControls) {
        final List<_Control>? queue = captured[key];
        if (queue == null || queue.isEmpty) continue;
        final _Control control = queue.removeAt(0);
        node.boxes[w] = control.rect;
        if (control.tall != null) node.tallBoxes[w] = control.tall!;
        if (control.off.isNotEmpty) node.offBoxes[w] = control.off;
      }
    }
  }

  /// The text each field starts with (`e` items: what the app's editable
  /// paints) goes into the document's field as its value -- an input's
  /// `value`, a textarea's content -- styled as the app draws it, rather than
  /// staying empty until Flutter takes over. An empty field's `e` item still
  /// gives the box and style typing takes; the hint the app paints in it
  /// becomes the field's placeholder, which goes as the visitor types (drawn
  /// over the field, it stayed on top of what was typed). Text of a field
  /// the document has no input for is drawn with the layer. A password
  /// field is never given a value.
  void _fillFields() {
    for (final (_Node node, String _, _Token token) in _docControls) {
      if (node.kind != 'field') continue;
      final bool textarea = token.name == 'textarea';
      // The snapshot never reads a password; one that came anyway is
      // swallowed, neither a value nor drawn.
      final bool secret = !textarea &&
          (_attr(token.source, 'type') ?? 'text').toLowerCase() == 'password';
      String? value;
      String? hint;
      for (final int w in node.boxes.keys) {
        final List<double> box = node.boxes[w]!;
        bool within(List<double> r) =>
            r[0] >= box[0] - 1 && r[1] >= box[1] - 1 &&
            r[0] + r[2] <= box[0] + box[2] + 1 && r[1] + r[3] <= box[1] + box[3] + 1;
        _Item? editable;
        for (final _Item item in widths[w].items) {
          if (item.used || item.kind != 'e' || !within(item.rect)) continue;
          editable = item;
          break;
        }
        if (editable == null) continue;
        editable.used = true;
        if (secret && editable.text.isNotEmpty) continue;
        final List<double> r = editable.rect;
        node.items[w] = editable;
        node.pads[w] = (math.max(0, r[0] - box[0]), math.max(0, box[0] + box[2] - r[0] - r[2]));
        if (textarea) {
          node.verticalPads[w] = (math.max(0, r[1] - box[1]), math.max(0, box[1] + box[3] - r[1] - r[3]));
        }
        if (editable.text.isNotEmpty) {
          value ??= editable.text;
          continue;
        }
        // Empty: the paragraph the app paints where its text would start
        // is the hint.
        for (final _Item item in widths[w].items) {
          if (item.used || item.kind != 't' || item.norm.isEmpty || !within(item.rect)) continue;
          final List<double> t = item.rect;
          if (t[1] + t[3] <= r[1] || t[1] >= r[1] + r[3]) continue;
          // Where the text starts (or ends, or centres): an icon at the
          // end of the field, or a glyph of an icon font, is not the hint.
          final bool aligned = (t[0] - r[0]).abs() <= 2 ||
              (t[0] + t[2] - r[0] - r[2]).abs() <= 2 ||
              (t[0] + t[2] / 2 - r[0] - r[2] / 2).abs() <= 2;
          if (!aligned || !item.text.runes.any(_readable)) continue;
          item.used = true;
          node.hints[w] = item;
          hint ??= item.text;
          break;
        }
      }
      if (hint != null && _attr(token.source, 'placeholder') == null) {
        token.source = _withAttr(token.source, 'placeholder', hint);
      }
      if (secret || value == null) continue;
      if (textarea) {
        if (_emptyTextareas.contains(token)) {
          token.replacement = '${token.source}${_elementText.convert(value)}';
        }
      } else if (_attr(token.source, 'value') == null) {
        token.source = _withAttr(token.source, 'value', value);
      }
    }
  }

  /// A control the layout never places (no box at any width, nothing of it
  /// painted) is kept for readers, its text hidden from the eye; it is still
  /// a Tab stop, so it is marked to show itself when focused.
  void _markReaderControls() {
    for (final (_Node node, String _, _Token token) in _docControls) {
      if (node.kind == 'field' || node.captured) continue;
      if (runs.any((_Node run) => run.container == node)) continue;
      token.source = _withClass(token.source, 'dvf');
    }
  }

  void _matchControls() {
    // A box with nothing painted in it is a control that is laid out and not
    // on screen: a closed menu's links. Placed, they would sit on top of the
    // page and take its clicks and its Tab stops. A field keeps its box: its
    // border is drawn by a painter the snapshot cannot read.
    for (final (_Node node, String _, _Token _) in _docControls) {
      if (node.boxes.isNotEmpty) node.captured = true;
      // A field is placed at every box it has: it is where a visitor taps
      // to type (Dartvel 3.47.8 to 3.47.9 left every field out of the
      // layout, under the box the app paints for it).
      if (node.kind == 'field') continue;
      bool covered = false;
      for (final int w in node.boxes.keys.toList()) {
        if (_coversScreen(node, w)) {
          covered = true;
          node.boxes.remove(w);
        } else if (!_paintedIn(node, w)) {
          node.boxes.remove(w);
        } else {
          _shrinkToOwnWords(node, w);
        }
      }
      // Never placed but for its screen-sized box: a reader control, which
      // shows itself when focused.
      if (covered && node.boxes.isEmpty) node.captured = false;
    }
  }

  /// Whether [control], painting no words of its own at width [w], has a box
  /// of half the screen or more: the page shell's scroll button or a modal
  /// barrier, not something a visitor sees and presses. Everything painted
  /// lies inside such a box, so [_paintedIn] counts it as painted; placed,
  /// it sat above the page and took every click (sigmadev.digital at 1366,
  /// "To the bottom", 3.47.10). It stays for readers and shows itself when
  /// the keyboard reaches it.
  bool _coversScreen(_Node control, int w) {
    for (final _Node run in runs) {
      if (run.container == control && run.items[w] != null) return false;
    }
    final List<double> box = control.boxes[w]!;
    final _Width width = widths[w];
    final double screen = width.width * (width.height > 0 ? width.height : width.width);
    return screen > 0 && box[2] * box[3] >= screen / 2;
  }

  /// A [control] that paints words of its own but whose box at width [w] is
  /// half the screen or more is a node merged into the page's (a Semantics
  /// that is not a container): its box is the page, not the control. Placed
  /// there it lay over every other control and took every click (dartvel.dev's
  /// "Search the site" on main after 3.50.10, pinned and lifted above all
  /// links). It is placed at the words it paints, which is where a visitor
  /// sees it and presses it.
  void _shrinkToOwnWords(_Node control, int w) {
    final List<double> box = control.boxes[w]!;
    final _Width width = widths[w];
    final double screen = width.width * (width.height > 0 ? width.height : width.width);
    if (screen <= 0 || box[2] * box[3] < screen / 2) return;
    double? left, top, right, bottom;
    for (final _Node run in runs) {
      if (run.container != control) continue;
      final _Item? item = run.items[w];
      if (item == null) continue;
      final List<double> r = item.rect;
      left = left == null ? r[0] : math.min(left, r[0]);
      top = top == null ? r[1] : math.min(top, r[1]);
      right = right == null ? r[0] + r[2] : math.max(right, r[0] + r[2]);
      bottom = bottom == null ? r[1] + r[3] : math.max(bottom, r[1] + r[3]);
    }
    if (left == null) return;
    control.boxes[w] = <double>[left, top!, right! - left, bottom! - top];
  }

  /// Whether anything is painted inside [control]'s box at width [w]: one of
  /// its own runs, or a piece of the layer (an icon, an image, a surface).
  bool _paintedIn(_Node control, int w) {
    for (final _Node run in runs) {
      if (run.container == control && run.items[w] != null) return true;
    }
    final List<double> box = control.boxes[w]!;
    for (final _Item item in widths[w].items) {
      final List<double> r = item.rect;
      if (r[0] >= box[0] - 1 && r[1] >= box[1] - 1 &&
          r[0] + r[2] <= box[0] + box[2] + 1 && r[1] + r[3] <= box[1] + box[3] + 1) {
        return true;
      }
    }
    return false;
  }

  void _buildLayer() {
    final Map<String, _Node> byKey = <String, _Node>{};
    for (int w = 0; w < widths.length; w++) {
      final Map<String, int> seen = <String, int>{};
      for (final _Item item in widths[w].items) {
        if (item.used) continue;
        final String kind = switch (item.kind) {
          'b' => 'box',
          'i' => 'image',
          't' || 'e' => 'decor',
          _ => '',
        };
        if (kind.isEmpty) continue;
        if (kind == 'image' && _safeSource(item.json['src']) == null) continue;
        if (kind == 'decor' && item.text.isEmpty) continue;
        final String identity = switch (kind) {
          'box' => 'b|${item.json['bg']}|${item.json['g']}|${item.json['bd']}',
          'image' => 'i',
          _ => 't|${item.text}',
        };
        final int occurrence = seen[identity] = (seen[identity] ?? -1) + 1;
        final String key = '$identity#$occurrence';
        final _Node node = byKey.putIfAbsent(key, () {
          final _Node created = _Node('dvp${_ids++}', kind);
          layer.add(created);
          return created;
        });
        node.items[w] = item;
      }
    }
    // In paint order, so a later piece covers an earlier one even where two
    // share a z.
    layer.sort((_Node a, _Node b) => _firstZ(a).compareTo(_firstZ(b)));
  }

  int _firstZ(_Node node) => node.items.values.first.z;

  /// The module each piece of the layer belongs to, by piece.
  final Map<_Node, String> _pieceModules = <_Node, String>{};

  /// Marks each piece of the layer painted inside one module's contribution
  /// -- a link the document marks `data-dv-module`, or a card or section
  /// the capture boxed (`k: m`) -- at every width it is painted at, so the
  /// server leaves it out with the contribution while the module is off
  /// (module_marks.dart). A card's surface went on showing, empty, when only
  /// its link was left out.
  /// Each piece of the layer painted inside the same row of a request-sized
  /// list at every width (`k: w` boxes, numbered in page order per list):
  /// `<list>|<index>`.
  final Map<_Node, String> _pieceRows = <_Node, String>{};

  void _markRowPieces() {
    final List<List<(String, List<double>)>> boxes = <List<(String, List<double>)>>[
      for (int w = 0; w < widths.length; w++) <(String, List<double>)>[],
    ];
    bool any = false;
    for (int w = 0; w < widths.length; w++) {
      final Map<String, int> counts = <String, int>{};
      for (final _Control control in widths[w].controls) {
        final String? row = control.row;
        if (row == null || !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(row)) continue;
        final int index = counts[row] = (counts[row] ?? -1) + 1;
        boxes[w].add(('$row|$index', control.rect));
        any = true;
      }
    }
    if (!any) return;
    bool inside(List<double> piece, List<double> box) =>
        piece[0] >= box[0] - 1 &&
        piece[1] >= box[1] - 1 &&
        piece[0] + piece[2] <= box[0] + box[2] + 1 &&
        piece[1] + piece[3] <= box[1] + box[3] + 1;
    for (final _Node piece in layer) {
      String? owner;
      bool everywhere = piece.items.isNotEmpty;
      for (final MapEntry<int, _Item> entry in piece.items.entries) {
        String? here;
        for (final (String row, List<double> box) in boxes[entry.key]) {
          if (inside(entry.value.rect, box)) {
            here = row;
            break;
          }
        }
        if (here == null || (owner != null && owner != here)) {
          everywhere = false;
          break;
        }
        owner = here;
      }
      if (everywhere && owner != null) _pieceRows[piece] = owner;
    }
  }

  void _markModulePieces() {
    final List<List<(String, List<double>)>> boxes = <List<(String, List<double>)>>[
      for (int w = 0; w < widths.length; w++) <(String, List<double>)>[],
    ];
    for (final (_Node node, String _, _Token token) in _docControls) {
      final String? module = _attr(token.source, 'data-dv-module');
      if (module == null) continue;
      for (final MapEntry<int, List<double>> box in node.boxes.entries) {
        boxes[box.key].add((module, box.value));
      }
    }
    for (int w = 0; w < widths.length; w++) {
      for (final _Control control in widths[w].controls) {
        if (control.module case final String module) boxes[w].add((module, control.rect));
      }
    }
    if (boxes.every((List<(String, List<double>)> list) => list.isEmpty)) return;
    bool inside(List<double> piece, List<double> box) =>
        piece[0] >= box[0] - 1 &&
        piece[1] >= box[1] - 1 &&
        piece[0] + piece[2] <= box[0] + box[2] + 1 &&
        piece[1] + piece[3] <= box[1] + box[3] + 1;
    for (final _Node piece in layer) {
      String? owner;
      bool everywhere = piece.items.isNotEmpty;
      for (final MapEntry<int, _Item> entry in piece.items.entries) {
        String? here;
        for (final (String module, List<double> box) in boxes[entry.key]) {
          if (inside(entry.value.rect, box)) {
            here = module;
            break;
          }
        }
        if (here == null || (owner != null && owner != here)) {
          everywhere = false;
          break;
        }
        owner = here;
      }
      if (everywhere && owner != null && RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(owner)) {
        _pieceModules[piece] = owner;
      }
    }
  }

  void _wrapText(List<_TextNode> texts) {
    for (final _TextNode text in texts) {
      if (text.slotOpen != null) {
        final bool whole =
            text.segments.length == 1 &&
            text.segments.single.start == 0 &&
            text.segments.single.end == text.norm.length;
        if (whole) {
          text.slotOpen!.replacement =
              '<span id="${text.segments.single.node.id}">${text.slotOpen!.source}';
          text.slotClose!.replacement = '${text.slotClose!.source}</span>';
        } else {
          text.slotOpen!.replacement =
              '<span class="dvu">${text.slotOpen!.source}';
          text.slotClose!.replacement = '${text.slotClose!.source}</span>';
        }
        continue;
      }
      final StringBuffer out = StringBuffer();
      int rawAt = 0;
      void plain(int end) {
        if (end <= rawAt) return;
        final String piece = text.raw.substring(rawAt, end);
        if (piece.trim().isEmpty) {
          out.write(_elementText.convert(piece));
        } else {
          // What the app does not paint as text: kept for readers.
          final String lead = piece.substring(
            0,
            piece.length - piece.trimLeft().length,
          );
          final String trail = piece.substring(piece.trimRight().length);
          out
            ..write(_elementText.convert(lead))
            ..write(
              '<span class="dvu">${_elementText.convert(piece.trim())}</span>',
            )
            ..write(_elementText.convert(trail));
        }
        rawAt = end;
      }

      for (final _Segment segment in text.segments) {
        final int rawStart = text.normToRaw[segment.start];
        final int rawEnd = text.normToRaw[segment.end - 1] + 1;
        plain(rawStart);
        out.write(
          '<span id="${segment.node.id}">${_subRuns(segment, text.raw.substring(rawStart, rawEnd))}</span>',
        );
        rawAt = rawEnd;
      }
      plain(text.raw.length);
      text.token.replacement = out.toString();
    }
  }

  /// [raw] with each run of the paragraph that is styled differently from its
  /// first in a span of its own.
  String _subRuns(_Segment segment, String raw) {
    final _Node node = segment.node;
    final _Item reference = node.items.values.first;
    final List<Map<String, Object?>> styles = reference.runs;
    if (styles.length < 2) return _elementText.convert(raw);
    // Which run each character of the paragraph's normalised text is in.
    final List<int> owner = <int>[];
    final StringBuffer joined = StringBuffer();
    bool space = true;
    for (int run = 0; run < styles.length; run++) {
      final String text = styles[run]['t'] as String? ?? '';
      for (int index = 0; index < text.length; index++) {
        final bool white = RegExp(r'\s').hasMatch(text[index]);
        if (white && space) continue;
        joined.write(white ? ' ' : text[index]);
        owner.add(run);
        space = white;
      }
    }
    // The same walk over the raw text, so each raw character has its run.
    final StringBuffer out = StringBuffer();
    int normIndex = 0;
    bool rawSpace = true;
    int? open;
    final String base = _inlineStyle(styles.first);
    for (int index = 0; index < raw.length; index++) {
      final bool white = RegExp(r'\s').hasMatch(raw[index]);
      int run = open ?? 0;
      if (!(white && rawSpace) && normIndex < owner.length) {
        run = owner[normIndex++];
      }
      rawSpace = white;
      final bool differs = run > 0 && _inlineStyle(styles[run]) != base;
      final int? want = differs ? run : null;
      if (want != open) {
        if (open != null) out.write('</span>');
        if (want != null) {
          final _Node sub = _Node('${node.id}-$want', 'sub')
            ..container = node
            ..subIndex = want;
          sub.items.addAll(node.items);
          if (!runs.any((_Node existing) => existing.id == sub.id)) {
            runs.add(sub);
          }
          out.write('<span id="${sub.id}">');
        }
        open = want;
      }
      out.write(_elementText.convert(raw[index]));
    }
    if (open != null) out.write('</span>');
    return out.toString();
  }

  String _moduleMark(_Node node) =>
      switch (_pieceModules[node]) {
        final String module => ' data-dv-module="$module"',
        null => '',
      } +
      switch (_pieceRows[node]) {
        final String row => ' data-dv-row="$row"',
        null => '',
      };

  /// Each picture of the layer: every copy of it, and the picture the app
  /// draws in a dark scheme when it draws another one there (a widget
  /// choosing its asset by the theme's brightness). Null to write the
  /// picture as it always was, with its `src` alone.
  final Map<_Node, _Picture?> _pictures = <_Node, _Picture?>{};

  _Picture? _picture(_Node node) => _pictures.putIfAbsent(node, () => _pictureOf(node));

  _Picture? _pictureOf(_Node node) {
    // A row's picture is the request's (@src, page_rows.dart): copies of
    // the capture's own would show the sample's.
    if (node.kind != 'image' || _pieceRows.containsKey(node)) return null;
    final List<double> drawn = <double>[
      for (final _Item item in node.items.values) item.rect[2],
    ];
    if (drawn.isEmpty) return null;
    final double narrowest = drawn.reduce(math.min);
    final double widest = drawn.reduce(math.max);
    final _Copies? light = _copiesOf(node.items.values, narrowest, widest);
    if (light == null) return null;
    final List<_Item> darkItems = <_Item>[
      for (final _Item item in node.items.values)
        if (item.dark != null) item.dark!,
    ];
    final _Copies? dark = darkItems.isEmpty ? null : _copiesOf(darkItems, narrowest, widest);
    final bool darkDiffers = dark != null && dark.picture != light.picture;
    if (!light.described && !darkDiffers) return null;
    return _Picture(
      light: light.srcset,
      lightDescribed: light.described,
      dark: darkDiffers ? dark.srcset : null,
      darkDescribed: darkDiffers && dark.described,
      sizes: _sizes(node),
    );
  }

  /// How wide [node] is drawn at each screen width, as the stylesheet places
  /// it: a `sizes` the browser picks a copy from.
  String _sizes(_Node node) {
    final List<(double, String)> steps = <(double, String)>[];
    for (final ({double from, int a, int b, int near}) range in _ranges) {
      final (List<double>, bool)? near = _boxAt(node, range.near);
      if (near == null) continue;
      final (List<double>, bool)? a = _boxAt(node, range.a);
      final (List<double>, bool)? b = _boxAt(node, range.b);
      final String width = a != null && b != null && range.a != range.b
          ? _linear(widths[range.a].width, a.$1[2], widths[range.b].width, b.$1[2])
          : '${_num(near.$1[2])}px';
      if (steps.isNotEmpty && steps.last.$2 == width) continue;
      steps.add((range.from, width));
    }
    if (steps.isEmpty) return '100vw';
    return <String>[
      for (int index = steps.length - 1; index >= 0; index--)
        index == 0 ? steps[index].$2 : '(min-width:${_num(steps[index].$1)}px) ${steps[index].$2}',
    ].join(', ');
  }

  String _layerHtml() {
    if (layer.isEmpty) return '';
    final StringBuffer out = StringBuffer(
      '<div class="dvp" aria-hidden="true">',
    );
    for (final _Node node in layer) {
      if (node.kind == 'image') {
        final _Item first = node.items.values.first;
        final bool belowFold = node.items.entries.every(
          (MapEntry<int, _Item> entry) =>
              entry.value.rect[1] > widths[entry.key].height,
        );
        final _Picture? picture = _picture(node);
        final String sizes = picture == null ? '' : ' sizes="${_attribute.convert(picture.sizes)}"';
        final String image =
            '<img id="${node.id}"${_moduleMark(node)} src="${_attribute.convert(_safeSource(first.json['src'])!)}"'
            '${picture != null && picture.lightDescribed ? ' srcset="${_attribute.convert(picture.light)}"$sizes' : ''}'
            ' alt="" decoding="async"${belowFold ? ' loading="lazy"' : ''}>';
        final String? dark = picture?.dark;
        if (dark == null) {
          out.write(image);
        } else {
          // The picture the app draws in a dark scheme: chosen by the
          // browser, in every browser, and the only one it fetches there.
          out.write(
            '<picture><source media="(prefers-color-scheme:dark)" srcset="${_attribute.convert(dark)}"'
            '${picture!.darkDescribed ? sizes : ''}>$image</picture>',
          );
        }
      } else {
        out.write('<i id="${node.id}"${_moduleMark(node)}></i>');
      }
    }
    out.write('</div>');
    return out.toString();
  }

  // -- The stylesheet.

  /// The ranges of widths the stylesheet switches at: each captured width,
  /// and each midpoint between two. Each range takes its boxes from the
  /// segment it is in and its styles from its nearer captured width.
  List<({double from, int a, int b, int near})> get _ranges {
    if (widths.length == 1) {
      return <({double from, int a, int b, int near})>[
        (from: 0, a: 0, b: 0, near: 0),
      ];
    }
    final List<({double from, int a, int b, int near})> ranges =
        <({double from, int a, int b, int near})>[];
    for (int index = 0; index + 1 < widths.length; index++) {
      final double mid = (widths[index].width + widths[index + 1].width) / 2;
      ranges
        ..add((
          from: index == 0 ? 0 : widths[index].width,
          a: index,
          b: index + 1,
          near: index,
        ))
        ..add((from: mid, a: index, b: index + 1, near: index + 1));
    }
    return ranges;
  }

  (String, String) _css() {
    final StringBuffer out = StringBuffer();
    // Usable fonts first, outside every gate: a face is only fetched when
    // something on the page is drawn in it.
    final StringBuffer gated = StringBuffer();
    final int controlZ =
        widths.fold<int>(
          0,
          (int top, _Width width) => math.max(top, width.topZ),
        ) +
        1;
    int nextControlZ = controlZ;
    for (final _Node control in controls) {
      control.controlZ = nextControlZ++;
    }
    // Every control is stacked above everything painted, so its text and
    // focus ring are never under a box. What the app pins to the screen and
    // paints after the page's links -- a consent banner, a bottom sheet, an
    // app bar -- has to be above them too, or a link scrolled under it shows
    // through (sigmadev.digital's hero buttons through its consent banner,
    // Dartvel 3.47.9): such a piece, and every pinned control, is lifted
    // above all controls, keeping its own order. A pinned piece painted
    // before any control's content -- a background -- stays where it is.
    _lift = nextControlZ;
    final Set<_Node> controlSet = controls.toSet();
    int? first;
    for (final _Node node in <_Node>[...runs, ...layer]) {
      if (!controlSet.contains(node.container)) continue;
      for (final _Item item in node.items.values) {
        first = first == null ? item.z : math.min(first, item.z);
      }
    }
    _firstControlContentZ = first;

    gated
      ..write('.dv-fallback:has(>.dvl){padding:0;scrollbar-width:none}')
      ..write('.dv-fallback:has(>.dvl)::-webkit-scrollbar{display:none}')
      ..write('.dvl{position:relative;min-height:100%}')
      ..write(
        '.dvl *:is(h1,h2,h3,h4,h5,h6,p,ul,ol,li,pre,code,figure,figcaption,nav,main,footer,header,'
        'section,strong,em,label,div,blockquote,a){margin:0!important;padding:0;border:0;'
        'background:none;list-style:none;text-decoration:none;color:inherit}',
      )
      ..write('.dvl .dvp{display:block;pointer-events:none}')
      ..write(
        '.dvl .dvp>*{position:absolute;left:-99999px;display:block;box-sizing:border-box;margin:0}',
      )
      // A picture with a second one for a dark scheme takes no box: its
      // image is placed as any other.
      ..write(layer.any((_Node node) => _picture(node)?.dark != null)
          ? '.dvl .dvp>picture{display:contents}'
              '.dvl .dvp>picture>img{position:absolute;left:-99999px;display:block;box-sizing:border-box;margin:0}'
          : '')
      ..write(
        '.dvl [id^=dvr]{position:absolute;left:-99999px;display:block;margin:0;box-sizing:border-box;'
        'overflow-wrap:break-word;text-decoration:none}',
      )
      ..write('.dvl [id^=dvr] [id^=dvr]{position:static;display:inline}')
      ..write(
        '.dvl input,.dvl textarea{background:transparent;border:0;color:inherit;font:inherit;'
        'box-sizing:border-box}',
      );
    // A password field's eye: the app paints it (an icon the layer draws)
    // and the document's reveal button is placed over it to take the press.
    // With the browser's own button chrome that button was a grey square
    // hiding the eye until Flutter took over (ChopDesk's sign-in, 3.50.9);
    // without it the app's eye shows through, and the button stays the Tab
    // stop, the name and the press.
    if (_docControls.any(((_Node, String, _Token) control) => control.$2 == 'r|')) {
      gated.write(
        '.dvl .dv-reveal{background:transparent;border:0;padding:0;margin:0;color:inherit;'
        'font:inherit;cursor:pointer;-webkit-appearance:none;appearance:none}',
      );
    }
    // Glyphs cut out of a gradient are drawn again when selected, in the
    // selection's own colour, so a selection never hides them.
    final bool gradientText = widths.any((_Width width) => width.items.any(
          (_Item item) => item.runs.any((Map<String, Object?> run) => run['g'] is String),
        ));
    if (gradientText) {
      gated.write('.dvl [id^=dvr]::selection{-webkit-text-fill-color:currentcolor}');
    }
    // A field's placeholder in the colour the app paints its hint.
    final StringBuffer darkHints = StringBuffer();
    for (final _Node node in controls) {
      if (node.hints.isEmpty) continue;
      final _Item hint = node.hints.values.first;
      final String? colour = _colour(hint.runs.isEmpty ? null : hint.runs.first['c']);
      if (colour != null) gated.write('#${node.id}::placeholder{color:$colour;opacity:1}');
      final _Item? dark = hint.dark;
      final String? darkColour = dark == null ? null : _colour(dark.runs.isEmpty ? null : dark.runs.first['c']);
      if (darkColour != null && darkColour != colour) {
        darkHints.write('#${node.id}::placeholder{color:$darkColour}');
      }
    }
    if (darkHints.isNotEmpty) gated.write('@media (prefers-color-scheme:dark){$darkHints}');
    for (final _Node node in layer) {
      if (node.kind != 'decor') continue;
      gated.write(
        '#${node.id}::before{content:"${_cssString(node.items.values.first.text)}"}',
      );
    }

    final List<({double from, int a, int b, int near})> ranges = _ranges;
    final Map<String, String> lastGeometry = <String, String>{};
    final Map<String, String> lastStyle = <String, String>{};
    final Map<String, String> lastDark = <String, String>{};
    final Map<String, String> lastTranslate = <String, String>{};
    final List<_Node> all = <_Node>[...layer, ...controls, ...runs];
    final Set<_Node> above = <_Node>{
      for (final _Node node in all)
        if (_aboveFold(node)) node,
    };
    final Map<String, List<String?>> geometries = <String, List<String?>>{
      for (final _Node node in all)
        if (node.kind != 'sub' && !node.inline) node.id: _geometries(node, ranges),
    };
    void placeAll(
      Iterable<_Node> nodes,
      StringBuffer into, {
      required bool withHeight,
    }) {
      for (int rangeIndex = 0; rangeIndex < ranges.length; rangeIndex++) {
        final ({double from, int a, int b, int near}) range =
            ranges[rangeIndex];
        final StringBuffer block = StringBuffer();
        final StringBuffer dark = StringBuffer();
        // The scroll height.
        final String height =
            'height:${_withOffTerms(_heightAware(_value(range, (int w) => <double>[_contentHeight(w)], 0), _contentSlope(range.near), range.near, _contentHeight, a: range.a, b: range.b), _offHeightTerms(range))}';
        if (withHeight && lastGeometry['.dvl'] != height) {
          block.write('.dvl{$height}');
          lastGeometry['.dvl'] = height;
        }
        // What is pinned above and below the region the app scrolls: an
        // anchor, a find match or a focused link is scrolled clear of it.
        final List<double>? region = widths[range.near].region;
        if (withHeight && region != null) {
          final double top = math.max(0, region[1]);
          final double end = widths[range.near].endInset;
          final String padding = top < 0.5 && end < 0.5
              ? ''
              : '.dv-fallback:has(>.dvl){scroll-padding:${_num(top)}px 0 ${_num(end)}px}';
          if ((lastGeometry['scroll-padding'] ?? '') != padding) {
            block.write(padding.isEmpty ? '.dv-fallback:has(>.dvl){scroll-padding:0}' : padding);
            lastGeometry['scroll-padding'] = padding;
          }
        }
        final Map<String, List<String>> styleGroups = <String, List<String>>{};
        final Map<String, List<String>> darkGroups = <String, List<String>>{};
        for (final _Node node in nodes) {
          if (node.kind != 'sub' && !node.inline) {
            final String? geometry = geometries[node.id]![rangeIndex];
            if (geometry != null) block.write('#${node.id}{$geometry}');
            if (_offModules.isNotEmpty) {
              final String translate = _translate(node, range);
              if ((lastTranslate[node.id] ?? 'none') != translate) {
                block.write('#${node.id}{translate:$translate}');
                lastTranslate[node.id] = translate;
              }
            }
          }
          final _Item? item = _nearItem(node, range);
          if (item == null) continue;
          final String style = _withResets(lastStyle[node.id], _style(node, item));
          bool styleWritten = false;
          if (style.isNotEmpty && lastStyle[node.id] != style) {
            styleGroups.putIfAbsent(style, () => <String>[]).add('#${node.id}');
            lastStyle[node.id] = style;
            styleWritten = true;
          }
          final String darkStyle = item.dark == null
              ? ''
              : _darkStyle(node, item, item.dark!);
          if (darkStyle.isNotEmpty &&
              (styleWritten || lastDark[node.id] != darkStyle)) {
            darkGroups
                .putIfAbsent(darkStyle, () => <String>[])
                .add('#${node.id}');
            lastDark[node.id] = darkStyle;
          }
        }
        styleGroups.forEach(
          (String style, List<String> ids) =>
              block.write('${ids.join(',')}{$style}'),
        );
        darkGroups.forEach(
          (String style, List<String> ids) =>
              dark.write('${ids.join(',')}{$style}'),
        );
        if (dark.isNotEmpty) {
          block.write('@media (prefers-color-scheme:dark){$dark}');
        }
        if (block.isEmpty) continue;
        if (range.from <= 0) {
          into.write(block);
        } else {
          into.write('@media (min-width:${_num(range.from)}px){$block}');
        }
      }
    }

    placeAll(all.where(above.contains), gated, withHeight: true);
    final StringBuffer later = StringBuffer();
    placeAll(
      all.where((_Node node) => !above.contains(node)),
      later,
      withHeight: false,
    );

    out.write(_fontFaces());
    // The page says which modules are off (data-dv-off, set by the server);
    // each one switches its moves on.
    // A set read together switches its correction on when every module in
    // it is off; see [_offPart].
    for (final String key in _offModules) {
      if (!_usedOffModules.contains(key)) continue;
      out.write('html');
      for (final String module in key.split(' ')) {
        out.write('[data-dv-off~=$module]');
      }
      out.write('{${_offVar(key)}:1}');
    }
    out.write('.dvl .dvp{display:none}');
    // A control's painted words that are not its name: only while laid out
    // (the reading column shows the name itself).
    if (_paintedOnly.isNotEmpty) {
      out.write('.dvl .dvo{display:none}');
    }
    out.write(
      '@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){$gated'
      '.dvl .dvu{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);'
      'white-space:nowrap}'
      // A link or field kept only for readers (a closed menu's) is still a
      // Tab stop; when the keyboard reaches it, it shows itself where the
      // reader can see it rather than taking an invisible stop.
      '.dvl .dvu:focus-within,.dvl .dvf:focus'
      '{position:fixed!important;left:8px!important;top:8px!important;width:auto!important;'
      'height:auto!important;display:block!important;'
      'overflow:visible;clip-path:none;white-space:normal;z-index:2147483647;padding:8px 12px;'
      'background:Canvas;color:CanvasText;outline:2px solid Highlight;border-radius:4px}'
      '.dvl .dvf:focus .dvu{position:static;width:auto;'
      'height:auto;overflow:visible;clip-path:none;white-space:normal}}}',
    );
    final String rest = later.isEmpty
        ? ''
        : '@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){$later}}';
    return (out.toString(), rest);
  }

  /// Whether [node] is on the first screens at some width: pinned, or
  /// starting within two screen heights of the top.
  bool _aboveFold(_Node node) {
    final _Node subject = node.kind == 'sub' ? node.container! : node;
    for (int w = 0; w < widths.length; w++) {
      final List<double>? box = subject.boxes[w] ?? subject.items[w]?.rect;
      if (box == null) continue;
      final _Item? item = subject.items[w];
      if (item != null && !item.scrolls) return true;
      if (box[1] < widths[w].height * 2) return true;
    }
    return false;
  }

  /// How much the scroll height grows per pixel of screen height at [w].
  double _contentSlope(int w) {
    final double? tall = widths[w].tallHeight;
    if (tall == null) return 0;
    double bottom = tall;
    final double inset = widths[w].tallEndInset;
    for (final _Item item in widths[w].items) {
      if (!item.scrolls) continue;
      // Not found at the second height: taken to stay where it is.
      final List<double> rect = item.tall?.rect ?? item.rect;
      bottom = math.max(bottom, rect[1] + rect[3] + inset);
    }
    return (bottom - _contentHeight(w)) / (tall - widths[w].height);
  }

  /// How each of a node's box values grows per pixel of screen height at
  /// [w], from the capture at a second height; null when it does not.
  List<double>? _heightSlope(_Node node, int w) {
    final double? tall = widths[w].tallHeight;
    if (tall == null) return null;
    final double span = tall - widths[w].height;
    List<double>? base;
    List<double>? other;
    if (node.kind == 'control' || node.kind == 'field') {
      base = node.boxes[w];
      other = node.tallBoxes[w];
    } else {
      final _Item? item = node.items[w];
      base = item?.rect;
      other = item?.tall?.rect;
      final _Node? container = node.container;
      final List<double>? outer = container?.boxes[w];
      if (outer != null && base != null && other != null) {
        final List<double>? outerTall = container!.tallBoxes[w];
        if (outerTall == null) return null;
        base = <double>[base[0] - outer[0], base[1] - outer[1], base[2], base[3]];
        other = <double>[other[0] - outerTall[0], other[1] - outerTall[1], other[2], other[3]];
      }
    }
    if (base == null || other == null) return null;
    final List<double> slope = <double>[
      for (int index = 0; index < 4; index++) (other[index] - base[index]) / span,
    ];
    return slope.every((double value) => value.abs() < 0.001) ? null : slope;
  }

  /// A length that grows by [slope] per pixel of screen height: [plain] when
  /// it does not, otherwise each captured value taken back to a screen of no
  /// height (so the heights two widths were captured at are not read as a
  /// change with width), moved linearly between widths [a] and [b] when both
  /// are given, plus the screen's height in `dvh`.
  String _heightAware(String plain, double slope, int near, double Function(int w) at, {int? a, int? b}) {
    if (slope.abs() < 0.001) return plain;
    double level(int w) => at(w) - slope * widths[w].height;
    double px, vw = 0;
    if (a != null && b != null && a != b) {
      final double wA = widths[a].width, wB = widths[b].width;
      vw = (level(b) - level(a)) / (wB - wA) * 100;
      px = level(a) - vw / 100 * wA;
    } else {
      px = level(near);
    }
    return _lengths(px, vw, slope * 100);
  }

  /// The modules, and sets of modules, the capture read the page with
  /// switched off: single ones first, then pairs, and so on.
  late final List<String> _offModules = (<String>{
    for (final _Width width in widths) ...width.offHeights.keys,
  }.toList())
    ..sort((String a, String b) {
      final int size = a.split(' ').length.compareTo(b.split(' ').length);
      return size != 0 ? size : a.compareTo(b);
    });

  /// The custom property that switches [key]'s part of each move on.
  static String _offVar(String key) => '--dvo-${key.split(' ').join('--')}';

  /// [key]'s part of a move, from [exact] (how far it moves with exactly
  /// those modules off; null where the capture did not find it): what the
  /// smaller sets read inside it do not already add up to. With every module
  /// in [key] off, the parts of all the sets inside it add up to the read of
  /// [key] itself, so two modules off is where the app draws it with those
  /// two off and not the sum of each one's own move. A set the capture did
  /// not read adds nothing, and the smaller ones add up as before.
  double _offPart(String key, double? Function(String key) exact) {
    final double? whole = exact(key);
    if (whole == null) return 0;
    final List<String> modules = key.split(' ');
    double inside = 0;
    for (final String other in _offModules) {
      if (other == key) continue;
      final List<String> parts = other.split(' ');
      if (parts.length >= modules.length || !parts.every(modules.contains)) continue;
      inside += _offPart(other, exact);
    }
    return whole - inside;
  }

  /// The modules some piece moves for: only they get a switch.
  final Set<String> _usedOffModules = <String>{};

  /// [node]'s box at [w] with [module] switched off, relative to what it is
  /// positioned in; null when the capture did not find it there.
  List<double>? _offBoxAt(_Node node, int w, String module) {
    if (node.kind == 'control' || node.kind == 'field') return node.offBoxes[w]?[module];
    final List<double>? rect = node.items[w]?.off[module];
    if (rect == null) return null;
    final _Node? container = node.container;
    final List<double>? outer = container?.boxes[w];
    if (outer == null) return rect;
    final List<double> outerOff = container!.offBoxes[w]?[module] ?? outer;
    return <double>[rect[0] - outerOff[0], rect[1] - outerOff[1], rect[2], rect[3]];
  }

  /// How far [node] moves at [w] with exactly the modules in [key] off:
  /// null where it is not on screen or was not found with them off.
  (double, double)? _exactShift(_Node node, int w, String key) {
    final (List<double>, bool)? base = _boxAt(node, w);
    if (base == null) return null;
    final List<double>? off = _offBoxAt(node, w, key);
    if (off == null) return null;
    return (off[0] - base.$1[0], off[1] - base.$1[1]);
  }

  /// [key]'s part of how far [node] moves at [w] (see [_offPart]).
  (double, double) _shift(_Node node, int w, String key) => (
        _offPart(key, (String k) => _exactShift(node, w, k)?.$1),
        _offPart(key, (String k) => _exactShift(node, w, k)?.$2),
      );

  /// `var(--dvo-<module>,0)*(<shift>)` for each module that moves something
  /// in [range], a shift at each end of it (moving linearly between them).
  List<String> _offTerms(
    ({double from, int a, int b, int near}) range,
    double Function(int w, String module) at, {
    bool linear = true,
  }) {
    final List<String> terms = <String>[];
    for (final String module in _offModules) {
      final double a = at(range.a, module), b = at(range.b, module), near = at(range.near, module);
      if (a.abs() < 0.5 && b.abs() < 0.5 && near.abs() < 0.5) continue;
      final String value = linear && range.a != range.b
          ? _linear(widths[range.a].width, a, widths[range.b].width, b)
          : '${_num(near)}px';
      terms.add('var(${_offVar(module)},0)*($value)');
      _usedOffModules.add(module);
    }
    return terms;
  }

  /// [node]'s `translate` in [range]: where the app moves it with each
  /// module that is off, or `none`.
  String _translate(_Node node, ({double from, int a, int b, int near}) range) {
    final bool linear = _boxAt(node, range.a) != null && _boxAt(node, range.b) != null;
    final List<String> x = _offTerms(range, (int w, String m) => _shift(node, w, m).$1, linear: linear);
    final List<String> y = _offTerms(range, (int w, String m) => _shift(node, w, m).$2, linear: linear);
    if (x.isEmpty && y.isEmpty) return 'none';
    String axis(List<String> terms) => terms.isEmpty ? '0px' : 'calc(${terms.join(' + ')})';
    return '${axis(x)} ${axis(y)}';
  }

  /// How the scroll height changes in [range] with each module that is off.
  List<String> _offHeightTerms(({double from, int a, int b, int near}) range) => _offTerms(
        range,
        (int w, String m) => _offPart(
          m,
          (String k) => switch (widths[w].offHeights[k]) {
            final double off => off - _contentHeight(w),
            null => null,
          },
        ),
      );

  static String _withOffTerms(String value, List<String> terms) =>
      terms.isEmpty ? value : 'calc($value + ${terms.join(' + ')})';

  double _contentHeight(int w) {
    double bottom = widths[w].height;
    final double inset = widths[w].endInset;
    for (final _Item item in widths[w].items) {
      if (item.scrolls) bottom = math.max(bottom, item.rect[1] + item.rect[3] + inset);
    }
    return bottom;
  }

  _Item? _nearItem(_Node node, ({double from, int a, int b, int near}) range) =>
      node.items[range.near];

  /// A node's box at width [w], relative to what it is positioned in, and
  /// whether it is pinned.
  (List<double>, bool)? _boxAt(_Node node, int w) {
    if (node.kind == 'control' || node.kind == 'field') {
      final List<double>? box = node.boxes[w];
      if (box == null) return null;
      return (box, !_controlScrolls(node, w));
    }
    final _Item? item = node.items[w];
    if (item == null) return null;
    final List<double> rect = item.rect;
    final _Node? container = node.container;
    final List<double>? outer = container == null ? null : container.boxes[w];
    if (outer != null) {
      return (
        <double>[rect[0] - outer[0], rect[1] - outer[1], rect[2], rect[3]],
        false,
      );
    }
    return (rect, !item.scrolls);
  }

  bool _controlScrolls(_Node control, int w) {
    for (final _Node run in runs) {
      if (run.container == control && run.items[w] != null) {
        return run.items[w]!.scrolls;
      }
    }
    final List<double> box = control.boxes[w]!;
    for (final _Item item in widths[w].items) {
      if (item.rect[0] >= box[0] - 1 &&
          item.rect[1] >= box[1] - 1 &&
          item.rect[0] + item.rect[2] <= box[0] + box[2] + 1 &&
          item.rect[1] + item.rect[3] <= box[1] + box[3] + 1) {
        return item.scrolls;
      }
    }
    return true;
  }

  /// A node's placement in [range]: null when it is not on screen there.
  ({String box, String display, String position, int? z, bool press})? _placement(
    _Node node,
    ({double from, int a, int b, int near}) range,
  ) {
    final (List<double>, bool)? near = _boxAt(node, range.near);
    final bool control = node.kind == 'control' || node.kind == 'field';
    if (near == null) {
      // A link not placed at this width whose text is painted: in the flow,
      // so its text is placed on its own.
      if (control && runs.any((_Node run) => run.container == node && run.items[range.near] != null)) {
        return (box: '', display: 'inline', position: 'static', z: null, press: false);
      }
      return null;
    }
    final (List<double>, bool)? a = _boxAt(node, range.a);
    final (List<double>, bool)? b = _boxAt(node, range.b);
    // Moves linearly between the two widths when it is on screen, and placed
    // the same way, at both.
    final bool linear =
        a != null &&
        b != null &&
        a.$2 == b.$2 &&
        range.a != range.b &&
        _sameContainer(node, range.a, range.b);
    String v(int index) => linear
        ? _linear(
            widths[range.a].width,
            a.$1[index],
            widths[range.b].width,
            b.$1[index],
          )
        : '${_num(near.$1[index])}px';
    final List<double>? slope = _heightSlope(node, range.near);
    String placed(int index) => _heightAware(
      v(index),
      slope == null ? 0 : slope[index],
      range.near,
      (int w) => (w == range.a ? a : w == range.b ? b : near)!.$1[index],
      a: linear ? range.a : null,
      b: linear ? range.b : null,
    );
    final bool pinned = near.$2;
    final _Item? item = node.items[range.near];
    final bool clamp =
        item != null &&
        item.kind == 't' &&
        (item.json['ml'] as num? ?? 0) > 1 &&
        item.json['ell'] == true;
    final bool fixed = control
        ? pinned
        : pinned && node.container?.boxes[range.near] == null;
    final int? z = control ? node.controlZ : item?.z;
    final int? first = _firstControlContentZ;
    // Pinned over the page's links: see _css. And pinned outside the region
    // the app scrolls (a header, a bottom bar, a rail): in the app that
    // region clips the page, so nothing that scrolls is ever drawn over it,
    // whatever the paint order. In the document the page scrolls under it.
    final bool outside = !control &&
        item != null &&
        widths[range.near].outsideRegion(item.rect);
    final bool lifted = fixed &&
        z != null &&
        (outside || (first != null && (control || z > first)));
    return (
      box: 'left:${placed(0)};top:${placed(1)};width:${placed(2)};height:${placed(3)}',
      display: clamp ? '-webkit-box' : 'block',
      position: fixed ? 'fixed' : 'absolute',
      z: lifted ? z + _lift : z,
      // A surface the app pins over the page's links and paints after them
      // (a consent banner, a bottom sheet, an app bar) takes the press, as
      // the app's own does: the layer is click-through, so without this a
      // press on its blank part reached the link hidden under it.
      press:
          lifted &&
          !control &&
          item != null &&
          node.kind == 'box' &&
          (_colour(item.json['bg']) != null || item.json['g'] is String),
    );
  }

  /// [node]'s declaration in each of [ranges], or null where nothing
  /// changes from the range before (the ranges are cumulative). Display is
  /// written when the node is off screen in some range or clamped, position
  /// when it is pinned in some range, so a later range always undoes an
  /// earlier one; the z-index when it changes.
  List<String?> _geometries(
    _Node node,
    List<({double from, int a, int b, int near})> ranges,
  ) {
    final List<({String box, String display, String position, int? z, bool press})?>
    placed = <({String box, String display, String position, int? z, bool press})?>[
      for (final ({double from, int a, int b, int near}) range in ranges)
        _placement(node, range),
    ];
    // A control the capture found no box for at any width is left alone.
    if ((node.kind == 'control' || node.kind == 'field') && !node.captured) {
      return List<String?>.filled(ranges.length, null);
    }
    final bool sayDisplay = placed.any(
      (p) => p == null || p.display != 'block',
    );
    final bool sayPosition =
        placed.any((p) => p != null && p.position != 'absolute') ||
        (node.kind == 'control' || node.kind == 'field');
    final List<String?> out = <String?>[];
    String? previous;
    int? lastZ;
    bool lastPress = false;
    for (final p in placed) {
      final String key = p == null
          ? 'none'
          : '${p.box}|${p.display}|${p.position}|${p.z}|${p.press}';
      if (key == previous) {
        out.add(null);
        continue;
      }
      previous = key;
      if (p == null) {
        out.add('display:none');
        continue;
      }
      out.add(
        <String>[
          if (p.box.isNotEmpty) p.box,
          if (sayDisplay) 'display:${p.display}',
          if (sayPosition) 'position:${p.position}',
          if (p.z != null && p.z != lastZ) 'z-index:${p.z}',
          if (p.press != lastPress) 'pointer-events:${p.press ? 'auto' : 'none'}',
        ].join(';'),
      );
      lastZ = p.z ?? lastZ;
      lastPress = p.press;
    }
    return out;
  }

  bool _sameContainer(_Node node, int a, int b) {
    final _Node? container = node.container;
    if (container == null) return true;
    return (container.boxes[a] == null) == (container.boxes[b] == null);
  }

  String _value(
    ({double from, int a, int b, int near}) range,
    List<double> Function(int w) at,
    int index,
  ) {
    if (range.a == range.b) return '${_num(at(range.near)[index])}px';
    return _linear(
      widths[range.a].width,
      at(range.a)[index],
      widths[range.b].width,
      at(range.b)[index],
    );
  }

  // -- Styles.

  String _style(_Node node, _Item item) {
    // In a sentence's line: styled as a run inside it, its line the sentence's.
    if (node.inline) {
      return node.kind == 'run' && item.runs.isNotEmpty ? _inlineStyle(item.runs.first) : '';
    }
    switch (node.kind) {
      case 'run':
        return _textStyle(
          item,
          item.runs.isEmpty ? const <String, Object?>{} : item.runs.first,
        );
      case 'sub':
        final List<Map<String, Object?>> styles = item.runs;
        if (node.subIndex >= styles.length) return '';
        return _inlineStyle(styles[node.subIndex]);
      case 'field':
        final Map<String, Object?> run =
            item.runs.isEmpty ? const <String, Object?>{} : item.runs.first;
        (double, double)? pad;
        (double, double)? vertical;
        node.items.forEach((int w, _Item own) {
          if (identical(own, item)) {
            pad = node.pads[w];
            vertical = node.verticalPads[w];
          }
        });
        return <String>[
          'font:${_font(run, item.json['lh'])}',
          ..._inlineExtras(run),
          'text-align:${_cssWord(item.json['al']) ?? 'left'}',
          if (pad != null)
            'padding:${_num(vertical?.$1 ?? 0)}${vertical == null ? '' : 'px'} '
                '${_num(pad!.$2)}px ${_num(vertical?.$2 ?? 0)}${vertical == null ? '' : 'px'} ${_num(pad!.$1)}px',
          if (item.json['nw'] != true) 'white-space:pre-wrap;resize:none;overflow:auto',
        ].join(';');
      case 'decor':
        return _textStyle(
              item,
              item.runs.isEmpty ? const <String, Object?>{} : item.runs.first,
            ) +
            ';user-select:none';
      case 'box':
        return _boxStyle(item);
      case 'image':
        final List<String> out = <String>[
          'object-fit:${_cssWord(item.json['fit']) ?? 'contain'}',
          if (item.json['pos'] is String)
            'object-position:${_cssWords(item.json['pos'] as String)}',
          if (item.json['rad'] is List)
            'border-radius:${_radii(item.json['rad'])}',
          if (item.json['op'] is num)
            'opacity:${_num((item.json['op']! as num).toDouble())}',
          ..._clip(item),
        ];
        return out.join(';');
      default:
        return '';
    }
  }

  String _darkStyle(_Node node, _Item light, _Item dark) {
    switch (node.kind) {
      case 'run':
      case 'decor':
      case 'field':
        final String colour =
            _colour(dark.runs.isEmpty ? null : dark.runs.first['c']) ?? '';
        final String lightColour =
            _colour(light.runs.isEmpty ? null : light.runs.first['c']) ?? '';
        return colour.isEmpty || colour == lightColour ? '' : 'color:$colour';
      case 'sub':
        if (node.subIndex >= dark.runs.length) return '';
        final String? colour = _colour(dark.runs[node.subIndex]['c']);
        final Object? gradient = dark.runs[node.subIndex]['g'];
        final Object? lightGradient = node.subIndex < light.runs.length
            ? light.runs[node.subIndex]['g']
            : null;
        return <String>[
          if (colour != null) 'color:$colour',
          if (gradient is String && gradient != lightGradient)
            'background-image:${_cssValue(gradient)}',
        ].join(';');
      case 'box':
        final String lightStyle = _boxStyle(light);
        final String darkStyle = _boxStyle(dark);
        return lightStyle == darkStyle ? '' : darkStyle;
      case 'image':
        if (_picture(node)?.dark != null) return '';
        final String? source = _safeSource(dark.json['src']);
        return source == null || source == _safeSource(light.json['src'])
            ? ''
            : 'content:url("${_cssString(source)}")';
      default:
        return '';
    }
  }

  String _textStyle(_Item item, Map<String, Object?> run) {
    final List<String> out = <String>[
      'font:${_font(run, item.json['lh'])}',
      ..._inlineExtras(run),
      'text-align:${_cssWord(item.json['al']) ?? 'left'}',
      if (item.json['dir'] == 'rtl') 'direction:rtl',
      'white-space:${item.json['nw'] == true ? 'pre' : 'pre-wrap'}',
      if (item.json['ell'] == true && (item.json['ml'] as num? ?? 1) <= 1)
        'overflow:hidden;text-overflow:ellipsis',
      if (item.json['ell'] == true && (item.json['ml'] as num? ?? 1) > 1)
        '-webkit-line-clamp:${(item.json['ml']! as num).toInt()};-webkit-box-orient:vertical;overflow:hidden',
      if (item.json['op'] is num)
        'opacity:${_num((item.json['op']! as num).toDouble())}',
      ..._clip(item),
    ];
    return out.join(';');
  }

  /// What a run inside a paragraph sets: everything but the line.
  String _inlineStyle(Map<String, Object?> run) {
    final String family = _family(run);
    return <String>[
      'font-family:$family',
      'font-size:${_num(_double(run['fs'], 14))}px',
      'font-weight:${(run['fw'] as num? ?? 400).toInt()}',
      'font-style:${run['it'] == true ? 'italic' : 'normal'}',
      ..._inlineExtras(run),
    ].join(';');
  }

  List<String> _inlineExtras(Map<String, Object?> run) => <String>[
    'color:${_colour(run['c']) ?? '#000000'}',
    if (run['ls'] is num) 'letter-spacing:${_num(_double(run['ls'], 0))}px',
    if (run['ws'] is num) 'word-spacing:${_num(_double(run['ws'], 0))}px',
    if (run['d'] is String)
      'text-decoration:${_cssWords(run['d'] as String)}${_colour(run['dc']) == null ? '' : ' ${_colour(run['dc'])}'}',
    if (run['sh'] is String) 'text-shadow:${_cssValue(run['sh'] as String)}',
    // Filled with a gradient (DVGradientSpan): still the text itself, its
    // glyphs cut out of the gradient, which runs along its line pieces laid
    // end to end as the app paints it.
    if (run['g'] is String) ...<String>[
      'background-image:${_cssValue(run['g'] as String)}',
      '-webkit-background-clip:text',
      'background-clip:text',
      '-webkit-text-fill-color:transparent',
    ],
  ];

  String _font(Map<String, Object?> run, Object? lineHeight) {
    final String size = _num(_double(run['fs'], 14));
    final String line = lineHeight is num
        ? '${_num(lineHeight.toDouble())}px'
        : 'normal';
    return '${run['it'] == true ? 'italic ' : ''}${(run['fw'] as num? ?? 400).toInt()} ${size}px/$line ${_family(run)}';
  }

  String _family(Map<String, Object?> run) {
    final String family = run['f'] is String && (run['f'] as String).isNotEmpty
        ? run['f'] as String
        : dvLayoutDefaultFamily;
    families.add(family);
    final Object? text = run['t'];
    if (text is! String || text.runes.any((int rune) => !_privateUse(rune))) {
      _readableFamilies.add(family);
    }
    // Only the fallbacks the app bundles: Flutter on the web draws with
    // those and its own fallback fonts, never the visitor's system fonts.
    // The theme's list is the capture host's platform default (Material's
    // Linux list on a Linux build box: Ubuntu, Cantarell, DejaVu Sans...);
    // named here, each missing one cost a font lookup before the first
    // paint, and one present drew in a font the app never shows.
    final List<String> fallback = <String>[
      for (final Object? name
          in (run['ff'] as List<Object?>? ?? const <Object?>[]))
        if (name is String && name.isNotEmpty && fonts.containsKey(name)) name,
    ];
    families.addAll(fallback);
    return <String>[
      '"${_cssString(family)}"',
      for (final String name in fallback) '"${_cssString(name)}"',
      'sans-serif',
    ].join(',');
  }

  String _boxStyle(_Item item) {
    final Map<String, Object?> json = item.json;
    final List<String> out = <String>[
      if (_colour(json['bg']) != null)
        'background-color:${_colour(json['bg'])}',
      if (json['g'] is String)
        'background-image:${_cssValue(json['g'] as String)}',
      if (json['rad'] is List) 'border-radius:${_radii(json['rad'])}',
      if (json['bd'] is List) ..._border(json['bd']! as List<Object?>),
      if (json['sh'] is String) 'box-shadow:${_cssValue(json['sh'] as String)}',
      if (json['op'] is num) 'opacity:${_num((json['op']! as num).toDouble())}',
      // An outline a described painter fills (a logo drawn as a path) clips
      // the box to it; a clip from a scroller is dropped for it, CSS taking
      // one clip-path.
      if (_shape(json['shape']) case final String shape) 'clip-path:$shape' else ..._clip(item),
    ];
    return out.join(';');
  }

  /// A described painter's outline as CSS `path()`: the SVG path data, in
  /// the box's own pixels, filled even-odd or non-zero. Anything but path
  /// commands and numbers is taken out, so the data cannot end the string
  /// or the style element.
  static String? _shape(Object? shape) {
    if (shape is! Map || shape['d'] is! String) return null;
    final String path = (shape['d']! as String).replaceAll(RegExp(r'[^MLHVCSQTAZmlhvcsqtaz0-9.,eE+\- ]'), '');
    if (path.trim().isEmpty) return null;
    return 'path(${shape['eo'] == true ? 'evenodd' : 'nonzero'},"$path")';
  }

  List<String> _border(List<Object?> border) {
    if (border.length < 2 || border[0] is! num) return const <String>[];
    final String colour = _colour(border[1]) ?? '#000000';
    if (border.length > 2 && border[2] is List) {
      final List<Object?> sides = border[2]! as List<Object?>;
      return <String>[
        'border-style:solid',
        'border-color:$colour',
        'border-width:${sides.map((Object? side) => '${_num(_double(side, 0))}px').join(' ')}',
      ];
    }
    return <String>[
      'border:${_num((border[0]! as num).toDouble())}px solid $colour',
    ];
  }

  /// [style] for a width, with each property a narrower width's [previous]
  /// style set and this one does not set back to its initial value. Each
  /// width's style is written only where it changes, and a later rule
  /// without a property leaves the earlier one in force: a clip at 1024
  /// (dartvel.dev's docs menu item at its panel's bottom edge) cut the item
  /// in half at every wider width.
  static String _withResets(String? previous, String style) {
    if (previous == null || previous.isEmpty || style.isEmpty) return style;
    Set<String> names(String css) => <String>{
      for (final String declaration in css.split(';'))
        if (declaration.contains(':')) declaration.substring(0, declaration.indexOf(':')).trim(),
    };
    final Set<String> now = names(style);
    final List<String> resets = <String>[
      for (final String name in names(previous))
        if (!now.contains(name) && _resettable.containsKey(name)) '$name:${_resettable[name]}',
    ];
    return resets.isEmpty ? style : '$style;${resets.join(';')}';
  }

  /// The properties a width's style may set and the next may not, with the
  /// value that undoes them.
  static const Map<String, String> _resettable = <String, String>{
    // Only properties no shorthand of another width's style overlaps:
    // undoing a `background` after a `background-image` would undo both.
    'clip-path': 'none',
    'opacity': '1',
    'box-shadow': 'none',
    'text-shadow': 'none',
    'filter': 'none',
    'transform': 'none',
    'border-radius': '0',
    'letter-spacing': 'normal',
    '-webkit-line-clamp': 'none',
  };

  List<String> _clip(_Item item) {
    final Object? clip = item.json['cl'];
    if (clip is! List || clip.length < 4) return const <String>[];
    final List<double> rect = item.rect;
    final double top = math.max(0, _double(clip[1], 0) - rect[1]);
    final double right = math.max(0, rect[0] + rect[2] - _double(clip[2], 0));
    final double bottom = math.max(0, rect[1] + rect[3] - _double(clip[3], 0));
    final double left = math.max(0, _double(clip[0], 0) - rect[0]);
    return <String>[
      'clip-path:inset(${_num(top)}px ${_num(right)}px ${_num(bottom)}px ${_num(left)}px)',
    ];
  }

  String _fontFaces() {
    final StringBuffer out = StringBuffer();
    for (final String family in families) {
      final List<DVLayoutFont>? files = fonts[family];
      if (files == null) continue;
      for (final DVLayoutFont font in files) {
        final String? url = _safeSource(font.url);
        if (url == null) continue;
        out.write(
          '@font-face{font-family:"${_cssString(family)}";src:url(${_cssUrl(url)});'
          'font-weight:${font.weight ?? (files.length == 1 ? '1 1000' : 400)};'
          'font-style:${font.style == 'italic' ? 'italic' : 'normal'};'
          // An icon font is blocked until it arrives: swapped, each icon is
          // the fallback's missing-glyph box in the first paint (dartvel.dev
          // on a phone). Text swaps, readable at once.
          'font-display:${_readableFamilies.contains(family) ? 'swap' : 'block'}}',
        );
      }
    }
    return out.toString();
  }
}

// ---------------------------------------------------------------------------
// Values.

/// `vA` at `wA` to `vB` at `wB` as `calc(Apx + Bvw)`.
String _linear(double wA, double vA, double wB, double vB) {
  final double slope = (vB - vA) / (wB - wA);
  final double intercept = vA - slope * wA;
  final double viewport = (slope * 100 * 10000).roundToDouble() / 10000;
  if (viewport == 0) return '${_num(vA)}px';
  return 'calc(${_num(intercept)}px + ${_num(viewport)}vw)';
}

/// `px + vw + vh` as CSS, the screen's height in `dvh` (the height it has
/// now, toolbars and all, which is the height the app lays out in).
String _lengths(double px, double vw, double vh) {
  double round(double value) => (value * 10000).roundToDouble() / 10000;
  final double width = round(vw), height = round(vh);
  final List<String> terms = <String>[
    if (_num(px) != '0' || (width == 0 && height == 0)) '${_num(px)}px',
    if (width != 0) '${_num(width)}vw',
    if (height != 0) '${_num(height)}dvh',
  ];
  if (terms.length == 1) return terms.single;
  return 'calc(${terms.join(' + ')})';
}

String _num(double value) {
  final double rounded = (value * 100).roundToDouble() / 100;
  if (rounded == rounded.roundToDouble()) return rounded.round().toString();
  return rounded.toString();
}

double _double(Object? value, double fallback) =>
    value is num ? value.toDouble() : fallback;

String _radii(Object? value) {
  final List<Object?> radii = value is List ? value : const <Object?>[];
  return radii.take(4).map((Object? r) => '${_num(_double(r, 0))}px').join(' ');
}

final RegExp _colourPattern = RegExp(
  r'^(#[0-9a-fA-F]{3,8}|rgba?\([0-9., ]+\))$',
);

String? _colour(Object? value) =>
    value is String && _colourPattern.hasMatch(value) ? value : null;

String? _cssWord(Object? value) =>
    value is String && RegExp(r'^[a-z-]+$').hasMatch(value) ? value : null;

String _cssWords(String value) =>
    value.replaceAll(RegExp(r'[^a-z0-9%. -]'), '');

/// A value made of numbers, units, colours and gradient words only.
String _cssValue(String value) =>
    value.replaceAll(RegExp(r'[^a-zA-Z0-9#%.,() -]'), '');

/// [text] inside a CSS string: quotes, backslashes, line breaks, `<` and
/// anything outside ASCII escaped, so nothing in it ends the string or the
/// style element.
String _cssString(String text) {
  final StringBuffer out = StringBuffer();
  for (final int rune in text.runes) {
    if (rune == 0x22 ||
        rune == 0x5C ||
        rune == 0x3C ||
        rune == 0x3E ||
        rune < 0x20 ||
        rune > 0x7E) {
      out.write('\\${rune.toRadixString(16)} ');
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

String _cssUrl(String url) => url.replaceAllMapped(
  RegExp(r'''[\s()'"\\<>]'''),
  (Match c) => Uri.encodeComponent(c.group(0)!),
);

/// A source a page may load: http(s), or a path relative to the site.
String? _safeSource(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final String source = value.trim();
  final Uri? uri = Uri.tryParse(source);
  if (uri == null) return null;
  if (uri.hasScheme && uri.scheme != 'http' && uri.scheme != 'https') {
    return null;
  }
  return source;
}

/// A character that reads as text: not a space, and not in a private use
/// area, where icon fonts put their glyphs.
bool _readable(int rune) =>
    !(rune >= 0xE000 && rune <= 0xF8FF) &&
    !(rune >= 0xF0000) &&
    String.fromCharCode(rune).trim().isNotEmpty;

/// Whether [rune] is in a private use area, where icon fonts put their
/// glyphs (MaterialIcons, CupertinoIcons).
bool _privateUse(int rune) =>
    (rune >= 0xE000 && rune <= 0xF8FF) || rune >= 0xF0000 || rune == 0x20;

// ---------------------------------------------------------------------------
// The theme: a page the build could not capture, in the app's own look.

/// The blocks the theme styles, besides links.
const Set<String> _themeRoles = <String>{'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'p', 'li'};

/// The id of the style element that carries [dvSsrFirstTheme] in a shell.
const String dvSsrThemeId = 'dv-ssr-theme';

/// [css] as the shell's theme style element.
String dvSsrFirstThemeStyle(String css) => '<style id="$dvSsrThemeId">${css.replaceAll('</', r'<\/')}</style>';

/// Whether [shell] carries a theme for pages the build could not capture.
bool dvHasSsrFirstTheme(String shell) => shell.contains('<style id="$dvSsrThemeId">');

/// The class a document laid out in the theme is wrapped in.
const String dvSsrThemeClass = 'dvt';

/// The app's look for a page the build could not capture, from the pages it
/// did: each `(semantic html, layout capture)` in [pages] is matched as
/// [dvSsrFirstLayout] matches it, and what the app painted for each kind of
/// block is read off the result.
///
/// A parameterised route's document is written on request from the
/// application's data (ChopDesk's menu at `/r/<slug>`), so there is no paint
/// snapshot of it to place box by box. Shown as the reading column in the
/// system font, it changed look entirely at the handover. With the theme it
/// is in the app's fonts, sizes, weights and colours for a heading of each
/// level, a paragraph, a list item and a link (light and dark), set in the
/// column the app sets its text in at each captured width, starting where the
/// app starts its first block and spaced as the app spaces blocks.
///
/// The stylesheet applies to a `.dvt` document, only on a screen with
/// scripting before the handover, like the layout. Null when nothing was
/// captured.
String? dvSsrFirstTheme(
  List<(String, Map<String, Object?>)> pages, {
  Map<String, List<DVLayoutFont>> fonts = const <String, List<DVLayoutFont>>{},
}) =>
    dvSsrFirstThemeFromPages(<DVSsrThemePage?>[
      for (final (String html, Map<String, Object?> capture) in pages) dvSsrFirstThemePage(html, capture, fonts: fonts),
    ], fonts: fonts);

/// What one page contributes to [dvSsrFirstTheme]: each captured width's
/// painted blocks, column and gaps, and the page's layout. Worked out page by
/// page, so a build can do it for many pages at once (each in an isolate)
/// and hand the results, in page order, to [dvSsrFirstThemeFromPages].
final class DVSsrThemePage {
  DVSsrThemePage._(this._layout, this._widths);

  /// The page's whole layout, which only the first page's is read from.
  final _Layout? _layout;
  final List<_ThemeWidth> _widths;

  /// This page's part without its layout: what a page after the first needs
  /// to carry, a fraction of the size to pass between isolates.
  DVSsrThemePage get withoutLayout => DVSsrThemePage._(null, _widths);
}

/// One width of one page, for the theme.
final class _ThemeWidth {
  _ThemeWidth(this.width);

  final int width;
  final List<(String, _Item)> styled = <(String, _Item)>[];

  /// The text column's left edge, right gutter and first block's top, when
  /// the page has a column at this width.
  (double, double, double)? column;
  final List<(String, double)> after = <(String, double)>[];

  /// What the app paints for a field and a button on this page at this
  /// width: its surface and its words.
  final List<(_Item, _Item?)> fields = <(_Item, _Item?)>[];
  final List<(_Item, _Item?)> buttons = <(_Item, _Item?)>[];
}

/// [html]'s contribution to the theme, laid out from [capture]; null when
/// the capture has no widths.
DVSsrThemePage? dvSsrFirstThemePage(
  String html,
  Map<String, Object?> capture, {
  Map<String, List<DVLayoutFont>> fonts = const <String, List<DVLayoutFont>>{},
}) {
  final List<_Width> widths = <_Width>[
    for (final Object? entry in (capture['widths'] as List<Object?>? ?? const <Object?>[]))
      if (entry is Map) _Width.fromJson(entry.cast<String, Object?>()),
  ]..sort((_Width a, _Width b) => a.width.compareTo(b.width));
  if (widths.isEmpty) return null;
  final _Layout layout = _Layout(widths, fonts)..run(html);
  return _themePageOf(layout, widths);
}

/// [dvSsrFirstLayout] and [dvSsrFirstThemePage] of the same page from one
/// layout: the build needs both for every captured page, and each lays the
/// page out in full. The document is [html] and the theme part null when the
/// capture has no widths, as each of the two gives.
({String document, DVSsrThemePage? theme}) dvSsrFirstLayoutWithTheme(
  String html,
  Map<String, Object?> capture, {
  Map<String, List<DVLayoutFont>> fonts = const <String, List<DVLayoutFont>>{},
}) {
  final List<_Width> widths = <_Width>[
    for (final Object? entry in (capture['widths'] as List<Object?>? ?? const <Object?>[]))
      if (entry is Map) _Width.fromJson(entry.cast<String, Object?>()),
  ]..sort((_Width a, _Width b) => a.width.compareTo(b.width));
  if (widths.isEmpty) return (document: html, theme: null);
  final _Layout layout = _Layout(widths, fonts);
  final String document = layout.run(html);
  return (document: document, theme: _themePageOf(layout, widths));
}

/// The surface and words the app paints for each field and button of the
/// page at width [w], into [part]: the largest box with a fill or border
/// inside the control's box, and the first words inside it.
void _themeControls(_Layout layout, _Width width, int w, _ThemeWidth part) {
  bool inside(List<double> piece, List<double> box) =>
      piece[0] >= box[0] - 1 &&
      piece[1] >= box[1] - 1 &&
      piece[0] + piece[2] <= box[0] + box[2] + 1 &&
      piece[1] + piece[3] <= box[1] + box[3] + 1;
  for (final (_Node node, String key, _Token _) in layout._docControls) {
    final bool field = node.kind == 'field';
    if (!field && !key.startsWith('b|')) continue;
    final List<double>? box = node.boxes[w];
    if (box == null) continue;
    _Item? surface;
    _Item? words;
    for (final _Item item in width.items) {
      if (!inside(item.rect, box)) continue;
      if (item.kind == 'b' && (_colour(item.json['bg']) != null || item.json['bd'] is List)) {
        if (surface == null || item.rect[2] * item.rect[3] > surface.rect[2] * surface.rect[3]) surface = item;
      } else if (words == null && (item.kind == 't' || item.kind == 'e') && item.runs.isNotEmpty) {
        words = item;
      }
    }
    if (field) {
      words ??= node.hints[w];
    }
    if (surface == null) continue;
    (field ? part.fields : part.buttons).add((surface, words));
  }
}

/// A field's or button's look for the reading column with scripting off:
/// its surface's fill, border and corners, its words' font and colour, and
/// the room the app leaves around them.
String _themeControlStyle(_Layout layout, (_Item, _Item?) sample, {required bool dark}) {
  final (_Item surface, _Item? words) = sample;
  final _Item? paint = dark ? surface.dark : surface;
  final Map<String, Object?>? run = switch (dark ? words?.dark : words) {
    final _Item item when item.runs.isNotEmpty => item.runs.first,
    _ => null,
  };
  final List<String> out = <String>[];
  if (paint != null) {
    final Map<String, Object?> json = paint.json;
    // No fill and no corners are the app's too: a field drawn as a line keeps
    // none of the reading column's own box under it.
    out.add('background-color:${_colour(json['bg']) ?? 'transparent'}');
    if (!dark) {
      out.add(json['rad'] is List ? 'border-radius:${_radii(json['rad'])}' : 'border-radius:0');
      out.add(json['bd'] is List ? layout._border(json['bd']! as List<Object?>).join(';') : 'border:0');
    } else if (json['bd'] is List) {
      final List<Object?> border = json['bd']! as List<Object?>;
      final String? colour = border.length > 1 ? _colour(border[1]) : null;
      if (colour != null) out.add('border-color:$colour');
    }
  }
  final String? textColour = run == null ? null : _colour(run['c']);
  if (textColour != null) out.add('color:$textColour');
  if (!dark && run != null && words != null) {
    out.add('font:${layout._font(run, words.json['lh'])}');
    final double left = math.max(0, words.rect[0] - surface.rect[0]).roundToDouble();
    final double top = math.max(0, (surface.rect[3] - words.rect[3]) / 2).roundToDouble();
    out.add('padding:${_num(top)}px ${_num(left)}px');
  }
  return out.join(';');
}

/// The stylesheet for fields and buttons with scripting off, from the
/// first page that paints each; empty when none does.
String _themeControlsCss(_Layout layout, List<(_Item, _Item?)> fields, List<(_Item, _Item?)> buttons) {
  const String fieldSelector = '.dv-fallback :is(input:not([type=hidden]):not([type=checkbox]):not([type=radio])'
      ':not([type=submit]):not([type=button]),textarea,select)';
  const String buttonSelector = '.dv-fallback :is(button,[role=button],input[type=submit],input[type=button])';
  final StringBuffer light = StringBuffer();
  final StringBuffer dark = StringBuffer();
  if (fields.isNotEmpty) {
    light.write('$fieldSelector{display:block;width:100%;box-sizing:border-box;margin:4px 0 12px;'
        '${_themeControlStyle(layout, fields.first, dark: false)}}');
    final String night = _themeControlStyle(layout, fields.first, dark: true);
    if (night.isNotEmpty) dark.write('$fieldSelector{$night}');
  }
  if (buttons.isNotEmpty) {
    light.write('$buttonSelector{display:inline-block;cursor:pointer;'
        '${_themeControlStyle(layout, buttons.first, dark: false)}}');
    final String night = _themeControlStyle(layout, buttons.first, dark: true);
    if (night.isNotEmpty) dark.write('$buttonSelector{$night}');
  }
  if (light.isEmpty) return '';
  return '@media (scripting:none){$light${dark.isEmpty ? '' : '@media (prefers-color-scheme:dark){$dark}'}}';
}

/// The theme part of a page [layout] has laid out at [widths].
DVSsrThemePage _themePageOf(_Layout layout, List<_Width> widths) {
  final List<_ThemeWidth> parts = <_ThemeWidth>[];
  for (int w = 0; w < widths.length; w++) {
    final int width = widths[w].width.round();
    final _ThemeWidth part = _ThemeWidth(width);
    parts.add(part);
    _themeControls(layout, widths[w], w, part);
    final List<(String, _Item)> blocks = <(String, _Item)>[];
    for (final _TextNode text in layout._texts) {
      final String? role = text.block;
      if (role == null || (text.control != null && role != 'a')) continue;
      for (final _Segment segment in text.segments) {
        final _Item? item = segment.node.items[w];
        if (item == null || !item.scrolls) continue;
        blocks.add((role, item));
        part.styled.add((role, item));
      }
    }
    final List<(String, _Item)> column = <(String, _Item)>[
      for (final (String role, _Item item) in blocks)
        if (role != 'a') (role, item),
    ]..sort(((String, _Item) a, (String, _Item) b) => a.$2.rect[1].compareTo(b.$2.rect[1]));
    if (column.isEmpty) continue;
    double left = double.infinity, right = 0;
    for (final (String _, _Item item) in column) {
      left = math.min(left, item.rect[0]);
      right = math.max(right, item.rect[0] + item.rect[2]);
    }
    part.column = (left, math.max(0, widths[w].width - right), column.first.$2.rect[1]);
    for (int index = 0; index + 1 < column.length; index++) {
      // The block under this one in the same column of text: the next
      // below it that it overlaps side to side, not the next in a grid
      // row beside it (ChopDesk's landing page).
      final _Item one = column[index].$2;
      int below = -1;
      for (int other = index + 1; other < column.length; other++) {
        final _Item candidate = column[other].$2;
        if (candidate.rect[1] < one.rect[1] + one.rect[3] - 1) continue;
        if (candidate.rect[0] < one.rect[0] + one.rect[2] && candidate.rect[0] + candidate.rect[2] > one.rect[0]) {
          below = other;
          break;
        }
      }
      if (below < 0) continue;
      final _Item next = column[below].$2;
      final double gap = next.rect[1] - (one.rect[1] + one.rect[3]);
      // A heading's space above it is the gap before it, and below it
      // the gap after it; a paragraph's or list item's is the gap to the
      // next of its kind. Margins collapse, so a paragraph followed by a
      // heading is as far from it as the app puts a heading.
      final String a = column[index].$1, b = column[below].$1;
      final String key = b.startsWith('h') && b != 'li'
          ? 'before:$b'
          : a.startsWith('h') && a != 'li'
              ? 'after:$a'
              : a == b
                  ? 'same:$a'
                  : '';
      if (key.isEmpty) continue;
      part.after.add((key, math.max(0, gap)));
    }
  }
  return DVSsrThemePage._(layout, parts);
}

/// [dvSsrFirstTheme] from each page's [dvSsrFirstThemePage], in page order.
String? dvSsrFirstThemeFromPages(
  List<DVSsrThemePage?> pages, {
  Map<String, List<DVLayoutFont>> fonts = const <String, List<DVLayoutFont>>{},
}) {
  // By width: each role's painted paragraphs, and each page's column.
  final Map<int, Map<String, List<_Item>>> styles = <int, Map<String, List<_Item>>>{};
  final Map<int, List<double>> lefts = <int, List<double>>{};
  final Map<int, List<double>> gutters = <int, List<double>>{};
  final Map<int, List<double>> tops = <int, List<double>>{};
  final Map<int, Map<String, List<double>>> after = <int, Map<String, List<double>>>{};
  _Layout? styler;
  final List<(_Item, _Item?)> fields = <(_Item, _Item?)>[];
  final List<(_Item, _Item?)> buttons = <(_Item, _Item?)>[];
  for (final DVSsrThemePage? page in pages) {
    if (page == null) continue;
    if (styler == null) {
      styler = page._layout;
      if (styler == null) throw StateError('The first page of the SSR-first theme was given without its layout.');
    }
    for (final _ThemeWidth part in page._widths) {
      final int width = part.width;
      fields.addAll(part.fields);
      buttons.addAll(part.buttons);
      for (final (String role, _Item item) in part.styled) {
        styles.putIfAbsent(width, () => <String, List<_Item>>{}).putIfAbsent(role, () => <_Item>[]).add(item);
      }
      final (double, double, double)? column = part.column;
      if (column == null) continue;
      lefts.putIfAbsent(width, () => <double>[]).add(column.$1);
      gutters.putIfAbsent(width, () => <double>[]).add(column.$2);
      tops.putIfAbsent(width, () => <double>[]).add(column.$3);
      for (final (String key, double gap) in part.after) {
        after.putIfAbsent(width, () => <String, List<double>>{}).putIfAbsent(key, () => <double>[]).add(gap);
      }
    }
  }
  if (styler == null || lefts.isEmpty) return null;
  final _Layout layout = styler;

  double median(List<double> values) {
    final List<double> sorted = <double>[...values]..sort();
    return sorted[sorted.length ~/ 2];
  }

  /// The paragraph that says most of [items]' text: the role's usual look.
  _Item usual(List<_Item> items) {
    final Map<String, int> weight = <String, int>{};
    final Map<String, _Item> sample = <String, _Item>{};
    for (final _Item item in items) {
      if (item.runs.isEmpty) continue;
      final String key = '${layout._font(item.runs.first, item.json['lh'])}|${item.runs.first['c']}';
      weight[key] = (weight[key] ?? 0) + item.text.length;
      sample.putIfAbsent(key, () => item);
    }
    String best = sample.keys.first;
    for (final String key in sample.keys) {
      if (weight[key]! > weight[best]!) best = key;
    }
    return sample[best]!;
  }

  final List<int> widths = lefts.keys.toList()..sort();
  final StringBuffer gated = StringBuffer()
    ..write('.dv-fallback:has(>.$dvSsrThemeClass){padding:0}')
    ..write('.$dvSsrThemeClass{box-sizing:border-box;padding-bottom:48px}')
    // `*:is`, not ` :is`: the page minifier takes the space before a colon.
    ..write('.$dvSsrThemeClass *:is(h1,h2,h3,h4,h5,h6,p,li){margin:0 0 16px}')
    // What is not a heading, paragraph or list item -- a label, a field, a
    // button, a table, a definition list, Studio's whole screen -- is in
    // the body text (the .dvt rule below), and a field or button keeps
    // the browser's shape in the app's type and colours, not its own.
    ..write('.$dvSsrThemeClass *:is(input,select,textarea,button){font:inherit;color:inherit;'
        'background:transparent;border:1px solid color-mix(in srgb,currentColor 35%,transparent);'
        'border-radius:8px;padding:8px 12px;box-sizing:border-box;max-width:100%}')
    ..write('.$dvSsrThemeClass *:is(button){cursor:pointer}')
    ..write('.$dvSsrThemeClass table{border-collapse:collapse;width:100%;margin:0 0 16px}')
    ..write('.$dvSsrThemeClass *:is(th,td){text-align:start;padding:8px 12px;vertical-align:top;'
        'border-bottom:1px solid color-mix(in srgb,currentColor 15%,transparent)}')
    ..write('.$dvSsrThemeClass *:is(th,dt,caption){font-weight:600}')
    ..write('.$dvSsrThemeClass caption{text-align:start;padding:0 0 8px}')
    ..write('.$dvSsrThemeClass dd{margin:0 0 12px}')
    ..write('.$dvSsrThemeClass nav ul{list-style:none;padding:0;display:flex;flex-wrap:wrap;gap:4px 16px}')
    ..write('.$dvSsrThemeClass nav li{margin:0}')
    // A side rail (`data-dv-rail`: Studio's sections): a row of links
    // above the content on a narrow window, a column beside it on a wide
    // one, where the app puts its rail. Its own top, not the one under the
    // site header the column was measured with.
    ..write('.$dvSsrThemeClass:has(>[data-dv-rail]){padding-top:24px}')
    // A document laid out on the window (`data-dv-layout=window`, Studio):
    // the app's type and colours, not the column measured from its pages,
    // which would put Studio where the app's own paragraphs sit. Full
    // width beside a rail; a short centred column (sign-in, setup) without.
    ..write('.$dvSsrThemeClass[data-dv-layout=window]{padding:24px}')
    ..write('.$dvSsrThemeClass[data-dv-layout=window]:not(:has(>[data-dv-rail])){'
        'box-sizing:border-box;max-width:420px;margin:0 auto;padding-top:max(40px,calc(50vh - 180px))}')
    ..write('.$dvSsrThemeClass [data-dv-rail] ul{list-style:none;padding:0;margin:0 0 16px;'
        'display:flex;flex-wrap:wrap;gap:4px 16px}')
    ..write('.$dvSsrThemeClass [data-dv-rail] a[aria-current=page]{text-decoration:underline}')
    ..write('@media (min-width:900px){'
        '.$dvSsrThemeClass:has(>[data-dv-rail]){display:grid;'
        'grid-template-columns:minmax(160px,220px) minmax(0,1fr);column-gap:32px;align-items:start}'
        '.$dvSsrThemeClass>[data-dv-rail]{grid-column:1;grid-row:1/span 999}'
        '.$dvSsrThemeClass:has(>[data-dv-rail])>:not([data-dv-rail]){grid-column:2}'
        '.$dvSsrThemeClass [data-dv-rail] ul{flex-direction:column;flex-wrap:nowrap}}');
  final Map<String, String> lastMargin = <String, String>{};
  final Map<String, String> lastLight = <String, String>{};
  final Map<String, String> lastDark = <String, String>{};
  for (int index = 0; index < widths.length; index++) {
    final int width = widths[index];
    final StringBuffer block = StringBuffer();
    final StringBuffer dark = StringBuffer();
    // The column: its left edge and right gutter move linearly to the next
    // captured width, as the layout's boxes do.
    String between(Map<int, List<double>> values) {
      final double here = median(values[width]!);
      if (widths.length < 2) return '${_num(here)}px';
      final int from = index + 1 < widths.length ? index : index - 1;
      final int a = widths[from], b = widths[from + 1];
      return _linear(a.toDouble(), median(values[a]!), b.toDouble(), median(values[b]!));
    }

    block.write('.$dvSsrThemeClass{padding-left:${between(lefts)};padding-right:${between(gutters)};'
        'padding-top:${_num(median(tops[width]!))}px}');
    final Map<String, List<_Item>> roles = styles[width] ?? const <String, List<_Item>>{};
    for (final String role in <String>[..._themeRoles, 'a']) {
      final List<_Item>? items = roles[role];
      if (items == null || items.isEmpty) continue;
      final _Item item = usual(items);
      final Map<String, Object?> run = item.runs.first;
      final String light = <String>[
        'font:${layout._font(run, item.json['lh'])}',
        ...layout._inlineExtras(run),
        if (role == 'a') 'text-decoration:none',
      ].join(';');
      // The space the app leaves after this kind of block at this width.
      final Map<String, List<double>> gapsHere = after[width] ?? const <String, List<double>>{};
      final bool heading = role.startsWith('h') && role != 'li';
      // The lower quartile, so the space where one section ends and the
      // next begins is not read as the space inside a text; below a block,
      // at most one and a half of its lines.
      final double line = (items.isEmpty ? null : usual(items).json['lh'] as num?)?.toDouble() ?? 24;
      String? space(String key, {required bool capped}) {
        final List<double>? gaps = gapsHere[key];
        if (gaps == null) return null;
        final List<double> sorted = <double>[...gaps]..sort();
        final double quartile = sorted[sorted.length ~/ 4];
        return '${_num(math.min(quartile, capped ? line * 1.5 : 96).clamp(0, 96).roundToDouble())}px';
      }

      final String? top = heading ? space('before:$role', capped: false) : null;
      final String? bottom = heading ? space('after:$role', capped: true) : space('same:$role', capped: true);
      if (role != 'a' && (top != null || bottom != null)) {
        final String margin = 'margin:${top ?? '0'} 0 ${bottom ?? '16px'}';
        if (lastMargin[role] != margin) {
          block.write('.$dvSsrThemeClass $role{$margin}');
          lastMargin[role] = margin;
        }
      }
      // The body text: everything in the document that no role above
      // styles takes the app's paragraph type and colour.
      if (role == 'p') {
        final String body = 'font:${layout._font(run, item.json['lh'])};color:${_colour(run['c']) ?? '#000000'}';
        if (lastLight[''] != body) {
          block.write('.$dvSsrThemeClass{$body}');
          lastLight[''] = body;
        }
      }
      if (lastLight[role] != light) {
        block.write('.$dvSsrThemeClass $role{$light}');
        lastLight[role] = light;
      }
      final Map<String, Object?>? darkRun = item.dark == null || item.dark!.runs.isEmpty ? null : item.dark!.runs.first;
      final String? darkColour = darkRun == null ? null : _colour(darkRun['c']);
      if (role == 'p' && darkColour != null && lastDark[''] != darkColour) {
        dark.write('.$dvSsrThemeClass{color:$darkColour}');
        lastDark[''] = darkColour;
      }
      if (darkColour != null && lastDark[role] != darkColour) {
        dark.write('.$dvSsrThemeClass $role{color:$darkColour}');
        lastDark[role] = darkColour;
      }
    }
    if (dark.isNotEmpty) block.write('@media (prefers-color-scheme:dark){$dark}');
    gated.write(index == 0 ? '$block' : '@media (min-width:${width}px){$block}');
  }
  return '${layout._fontFaces()}'
      '@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){$gated}}'
      // With scripting off: the reading column's fields and buttons.
      '${_themeControlsCss(layout, fields, buttons)}';
}

/// A picture of the layer as the first paint writes it ([_Layout._picture]).
class _Picture {
  const _Picture({
    required this.light,
    required this.lightDescribed,
    required this.dark,
    required this.darkDescribed,
    required this.sizes,
  });

  /// The `srcset` of the picture: its copies with their widths when
  /// [lightDescribed], otherwise its one address.
  final String light;
  final bool lightDescribed;

  /// The same for the picture the app draws in a dark scheme, when it draws
  /// another one there.
  final String? dark;
  final bool darkDescribed;

  /// How wide it is drawn at each screen width.
  final String sizes;
}

/// The copies of one picture, read off the items that draw it.
class _Copies {
  const _Copies(this.picture, this.srcset, {required this.described});

  /// The picture they are copies of: its own address.
  final String picture;
  final String srcset;

  /// Whether [srcset] lists copies with their widths, not one address.
  final bool described;
}

/// The copies of the picture [items] draw (the same picture at each
/// captured width): each copy the app drew (a variant, whose width its
/// address says) and each it listed (`set`), from the one a screen
/// [narrowest] wide needs to the one a screen three device pixels to the
/// pixel needs where it is drawn [widest] wide. Null when the items draw
/// different pictures, or none the page may show.
_Copies? _copiesOf(Iterable<_Item> items, double narrowest, double widest) {
  String? picture;
  String? address;
  final Map<int, String> copies = <int, String>{};
  for (final _Item item in items) {
    final String? source = _safeSource(item.json['src']);
    if (source == null) return null;
    final ({String src, int width})? variant = dvImageVariantOf(source);
    final String own = variant?.src ?? source;
    if (picture != null && picture != own) return null;
    picture = own;
    address ??= source;
    if (variant != null) copies[variant.width] = source;
    final Object? listed = item.json['set'];
    if (variant != null && listed is List) {
      for (final Object? copy in listed) {
        if (copy is! List || copy.length != 2 || copy[0] is! num || copy[1] is! String) continue;
        final String? url = _safeSource(copy[1]);
        final int width = (copy[0]! as num).toInt();
        if (url != null && width > 0) copies[width] = url;
      }
    }
  }
  if (picture == null || address == null) return null;
  final List<int> sorted = copies.keys.toList()..sort();
  int from = sorted.indexWhere((int width) => width >= narrowest);
  if (from < 0) from = sorted.length - 1;
  int to = sorted.indexWhere((int width) => width >= widest * 3);
  if (to < 0) to = sorted.length - 1;
  final List<int> kept = from < 0 ? const <int>[] : sorted.sublist(from, math.max(from, to) + 1);
  if (kept.length < 2) return _Copies(picture, address, described: false);
  return _Copies(
    picture,
    <String>[for (final int width in kept) '${copies[width]} ${width}w'].join(', '),
    described: true,
  );
}
