/// Turning a page's semantics tree into the HTML a crawler reads.
///
/// The previous version of this read string literals out of the page source
/// and emitted one `<p>` per source line. It could not tell a heading from a
/// sentence, split sentences across three paragraphs wherever the author had
/// wrapped them, turned shell commands into prose, and produced no links at
/// all — so a site built with Dartvel had no internal link graph.
///
/// It could not do better. `Heading('x')` is an application component, and
/// the generator has no way to know what one means without being told the
/// application's own widget names, which is not something a framework should
/// know.
///
/// The semantics tree already carries exactly this and is not a guess: it is
/// the same structure a screen reader is given, so anything wrong here is
/// wrong for a person using one. Flutter emits it as real DOM on the web,
/// with `<a href>` for links and roles and levels for everything else.
library dartvel_cli.build.semantic_html;

import 'dart:convert';

import 'package:dartvel_core/framework.dart' show dvDocumentField, dvDocumentTrap, dvInputModes;

/// One node of a page's semantics tree.
class DVSemanticNode {
  const DVSemanticNode({
    this.role,
    this.headingLevel,
    this.label,
    this.href,
    this.media,
    this.fieldType,
    this.fieldInputMode,
    this.fieldAutocomplete,
    this.fieldSmsCode = false,
    this.inSentence = false,
    this.sameTab = false,
    this.module,
    this.row,
    this.children = const <DVSemanticNode>[],
  });

  /// The ARIA role Flutter gave it, where it gave one.
  final String? role;

  /// 1 to 6 for a heading, null otherwise.
  final int? headingLevel;

  /// The text a screen reader would announce.
  final String? label;

  /// Where a link goes.
  final String? href;

  /// What a player or camera box declared about itself: `src`, `poster` and
  /// caption `tracks` (`srclang`, `label`, `src`). Null for every other node.
  final Map<String, Object?>? media;

  /// For a text field, what kind: an `<input>`'s type (`text`, `email`,
  /// `password`, ...) or `textarea`. Null for every other node.
  final String? fieldType;

  /// For a text field, the `inputmode` Flutter wrote on its `<input>` for the
  /// field's kind (`tel`, `decimal`, ...). Null where it named no keyboard.
  final String? fieldInputMode;

  /// For a text field, the `autocomplete` token Flutter wrote for its autofill
  /// hint (`email`, `tel`, ...). Null where there was none: Flutter writes
  /// `off` and `on` for a field with no hint, and those are not a hint.
  final String? fieldAutocomplete;

  /// For a text field, whether it takes a code sent by text message: the app
  /// marked it with the semantics identifier `dartvel:sms-code`
  /// (`DVInputKind.smsCode`). The document writes it as a `one-time-code`
  /// input carrying the WebOTP script (`dvWebOtpScript` in dartvel_core).
  final bool fieldSmsCode;

  /// Placed inside a run of text (DVWidgetSpan in dartvel_flutter): its
  /// parent is a sentence, and the document writes the parent's pieces as one
  /// paragraph with this one in its place.
  final bool inSentence;

  /// A link to another site that asked to open in this tab
  /// (`dartvel:same-tab`, DVLinkTarget.sameTab in dartvel_flutter): written
  /// with no `target=_blank`, as the running app follows it.
  final bool sameTab;

  /// The module whose contribution to a slot this is (`dartvel:module|<id>`):
  /// the document marks it `data-dv-module`, and the server leaves it out
  /// while that module is switched off. Null for what the application drew.
  final String? module;

  /// The list this node is a row of (`dartvel:row|<name>`, from
  /// `DVModifier.pageRow`): the document writes it as `<div data-dv-row>`
  /// around what it holds, so the server can lay out as many rows as a
  /// request has. Null for anything else.
  final String? row;

  /// This node as the application's own: the same, with no module.
  DVSemanticNode withoutModule() => DVSemanticNode(
        role: role,
        headingLevel: headingLevel,
        label: label,
        href: href,
        media: media,
        fieldType: fieldType,
        fieldInputMode: fieldInputMode,
        fieldAutocomplete: fieldAutocomplete,
        fieldSmsCode: fieldSmsCode,
        inSentence: inSentence,
        sameTab: sameTab,
        row: row,
        children: children,
      );

  /// This node as it is inside its row: the same, with no row.
  DVSemanticNode withoutRow() => DVSemanticNode(
        role: role,
        headingLevel: headingLevel,
        label: label,
        href: href,
        media: media,
        fieldType: fieldType,
        fieldInputMode: fieldInputMode,
        fieldAutocomplete: fieldAutocomplete,
        fieldSmsCode: fieldSmsCode,
        inSentence: inSentence,
        sameTab: sameTab,
        module: module,
        children: children,
      );

  final List<DVSemanticNode> children;

  static String? _inputMode(Object? value) =>
      value is String && dvInputModes.contains(value) ? value : null;

  static String? _autocomplete(Object? value) {
    if (value is! String) return null;
    final String token = value.trim();
    return token.isEmpty || token == 'on' || token == 'off' ? null : token;
  }

  /// Read a node emitted by the prerender step.
  static DVSemanticNode fromJson(Map<String, Object?> json) => DVSemanticNode(
        role: json['role'] as String?,
        headingLevel: (json['level'] as num?)?.toInt(),
        label: (json['label'] as String?)?.trim(),
        href: json['href'] as String?,
        media: json['media'] is Map
            ? (json['media']! as Map).cast<String, Object?>()
            : null,
        fieldType: json['field'] as String?,
        fieldInputMode: _inputMode(json['inputmode']),
        fieldAutocomplete: _autocomplete(json['autocomplete']),
        fieldSmsCode: json['smsCode'] == true,
        inSentence: json['inSentence'] == true,
        sameTab: json['sameTab'] == true,
        module: json['module'] as String?,
        row: json['row'] as String?,
        children: <DVSemanticNode>[
          for (final Object? child
              in (json['children'] as List<Object?>? ?? const <Object?>[]))
            if (child is Map)
              DVSemanticNode.fromJson(child.cast<String, Object?>()),
        ],
      );

  /// Read a whole tree from the prerender step's JSON.
  static List<DVSemanticNode> listFromJson(String source) {
    final Object? decoded = jsonDecode(source);
    if (decoded is! List) return const <DVSemanticNode>[];
    return <DVSemanticNode>[
      for (final Object? node in decoded)
        if (node is Map) DVSemanticNode.fromJson(node.cast<String, Object?>()),
    ];
  }
}

const HtmlEscape _text = HtmlEscape(HtmlEscapeMode.element);
const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);

/// Render [nodes] as semantic HTML.
///
/// Every element earns its tag from the role Flutter gave the widget, so a
/// heading is a heading because the application said so and not because a
/// string looked short.
///
/// [ownHost] says whether a host is this application's own (its
/// `seo.siteUrl` and `dartvel.hosts`, see [dvOwnHostCheck]): a link to one
/// stays in this tab, as in the running app, where a link to anywhere else
/// opens beside the page.
String dvSemanticHtml(List<DVSemanticNode> nodes, {bool Function(String host)? ownHost}) {
  final buffer = StringBuffer();
  final bool Function(String host)? before = _ownHost;
  _ownHost = ownHost;
  try {
    _write(buffer, nodes, 0, _Fields());
  } finally {
    _ownHost = before;
  }
  return buffer.toString().trimRight();
}

/// The [dvSemanticHtml] call's [ownHost], for the writers below it.
bool Function(String host)? _ownHost;

/// Numbers the fields of one document, so each label points at its own input.
class _Fields {
  int count = 0;
}

void _write(StringBuffer out, List<DVSemanticNode> nodes, int depth,
    _Fields fields) {
  for (final DVSemanticNode node in nodes) {
    final String? label = node.label?.trim();
    final bool hasLabel = label != null && label.isNotEmpty;

    // The eye the running app drew beside a password field. The field below
    // writes the document's own, which works before Flutter has run; this one
    // would be a second button with the same name.
    if (node.role == 'reveal') continue;

    // A row of a list whose length changes by request (DVModifier.pageRow):
    // one element around what it holds, which the server repeats or leaves
    // out to match the request's rows (page_rows.dart in dartvel_core).
    final String? row = node.row;
    if (row != null) {
      if (RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(row)) out.writeln('<div data-dv-row="$row">');
      _write(out, <DVSemanticNode>[node.withoutRow()], depth, fields);
      if (RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(row)) out.writeln('</div>');
      continue;
    }

    // A module's contribution: marked, so the server can leave it out while
    // the module is off (module_marks.dart in dartvel_core). A link carries
    // the mark itself; anything else is one element around what it holds.
    final String? module = _moduleOf(node);
    if (module != null && (node.href == null || node.href!.isEmpty)) {
      out.writeln('<div data-dv-module="$module">');
      _write(out, <DVSemanticNode>[node.withoutModule()], depth, fields);
      out.writeln('</div>');
      continue;
    }

    if (node.role == 'textbox' && node.fieldType != null) {
      if (hasLabel) {
        _writeField(out, node.fieldType!, label, ++fields.count,
            inputMode: node.fieldInputMode,
            autocomplete: node.fieldAutocomplete,
            smsCode: node.fieldSmsCode);
        // The form's honeypot, once per document (dartvel.forms): a field
        // only a bot fills, carried into the app with the rest.
        if (fields.count == 1) out.writeln(dvDocumentTrap());
      }
      continue;
    }

    // A link is a link even when it wraps other things: an anchor around an
    // image and a caption is one destination, not three.
    if (node.href != null && node.href!.isNotEmpty) {
      final String name = hasLabel ? label : _flattenRaw(node.children);
      if (name.isEmpty) continue;
      // title and aria-label are the control's name twice over: the tooltip a
      // pointer sees and the name a screen reader reads, the same words the
      // running app shows on hover (see tooltips.dart in dartvel_flutter).
      out.writeln('<a ${module == null ? '' : 'data-dv-module="$module" '}href="${_attribute.convert(node.href!)}"${node.sameTab ? '' : _newTab(node.href!)}'
          '${_nameAttributes(name)}>${_text.convert(name)}</a>');
      continue;
    }

    // A paragraph with links placed in it: its runs of text and its links are
    // the pieces of one sentence, and go out as one paragraph with each link
    // in its place. As elements of their own they read "Get a free quote .
    // Our privacy policy ," -- a line per piece in a selection, no match for
    // "free quote." in the browser's find, and a pause at every piece for a
    // screen reader.
    if (node.children.any((DVSemanticNode child) => child.inSentence)) {
      final String sentence = _sentence(node);
      if (sentence.isNotEmpty) out.writeln('<p>$sentence</p>');
      continue;
    }

    final int? level = node.headingLevel;
    if (level != null && level >= 1 && level <= 6 && hasLabel) {
      out.writeln('<h$level>${_slotted(node, label)}</h$level>');
      continue;
    }

    // Request-time text (`DVModifier.pageSlot`): the server fills it on each
    // request, so the build's day is never what a reader is served.
    if (_slotName(node) != null) {
      if (hasLabel) out.writeln('<p>${_slotted(node, label)}</p>');
      _write(out, node.children, depth + 1, fields);
      continue;
    }

    if (node.media != null) {
      _writeMedia(out, node, hasLabel ? label : null);
      continue;
    }

    switch (node.role) {
      case 'hoverable':
        // A drop zone or draggable is a named surface, not a button. Keep
        // its children: a zone can contain text, links or other controls.
        final String name = hasLabel ? label : _flattenRaw(node.children);
        if (name.isNotEmpty) {
          out.writeln('<div role="group"${_nameAttributes(name)}>');
          if (node.children.isEmpty) out.writeln(_text.convert(name));
          _write(out, node.children, depth + 1, fields);
          out.writeln('</div>');
        } else {
          _write(out, node.children, depth + 1, fields);
        }
        continue;
      case 'navigation':
        out.writeln('<nav>');
        _write(out, node.children, depth + 1, fields);
        out.writeln('</nav>');
        continue;
      case 'main':
        out.writeln('<main>');
        _write(out, node.children, depth + 1, fields);
        out.writeln('</main>');
        continue;
      case 'contentinfo':
        out.writeln('<footer>');
        _write(out, node.children, depth + 1, fields);
        out.writeln('</footer>');
        continue;
      case 'list':
        out.writeln('<ul>');
        for (final DVSemanticNode item in node.children) {
          final String inner = item.label?.trim().isNotEmpty == true
              ? _text.convert(item.label!.trim())
              : _flatten(item.children);
          if (inner.isNotEmpty) out.writeln('<li>$inner</li>');
        }
        out.writeln('</ul>');
        continue;
      case 'img':
        // No source: the semantics tree carries what an image *is*, not where
        // it came from. An <img> with no src is a broken image, so the
        // description is emitted as one rather than as a tag that 404s.
        if (hasLabel) {
          out.writeln('<figure role="img" aria-label='
              '"${_attribute.convert(label)}">'
              '<figcaption>${_text.convert(label)}</figcaption></figure>');
        }
        // And whatever it wraps. A role is a description of one node, never a
        // promise that nothing is under it.
        _write(out, node.children, depth + 1, fields);
        continue;
      case 'code':
        // Preformatted, because in code the line breaks are the content. A
        // <p> would collapse them and a shell session would become one line.
        if (hasLabel) {
          out.writeln('<pre><code>${_text.convert(label)}</code></pre>');
        }
        _write(out, node.children, depth + 1, fields);
        continue;
      case 'button':
        // A control that wraps the page is still a control, and the page is
        // still the page. Writing the label and stopping is what shipped
        // "To the bottom To the bottom" as the entire crawler-visible body of
        // every page on the site: the scroll button's node sat above the
        // document, and the document went out with it.
        if (hasLabel) {
          out.writeln('<p><strong role="button"${_nameAttributes(label)}>'
              '${_text.convert(label)}</strong></p>');
        }
        _write(out, node.children, depth + 1, fields);
        continue;
    }

    if (hasLabel) {
      out.writeln('<p>${_text.convert(label)}</p>');
    }
    _write(out, node.children, depth + 1, fields);
  }
}

/// The module a node came from, when it is a plain id.
String? _moduleOf(DVSemanticNode node) {
  final String? id = node.module;
  return id != null && RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(id) ? id : null;
}

/// The slot a node was marked with, when it is a plain name.
String? _slotName(DVSemanticNode node) {
  final String? role = node.role;
  if (role == null || !role.startsWith('slot:')) return null;
  final String name = role.substring('slot:'.length);
  return RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name) ? name : null;
}

/// [label] escaped, inside the slot's span when [node] is marked with one.
String _slotted(DVSemanticNode node, String label) {
  final String? name = _slotName(node);
  final String text = _text.convert(label);
  return name == null ? text : '<span data-dv-slot="$name">$text</span>';
}

/// A source a page may load: http(s), or a path relative to the site.
/// Anything with another scheme -- `javascript:`, `data:`, `file:` -- is
/// dropped rather than written into an attribute a browser acts on.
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

/// A player as the element a browser plays, or a camera as a placeholder.
///
/// The player's own controls are not written out: in the document they are
/// the browser's, and Flutter's Play and Mute repeated as paragraphs would
/// be words with nothing to press.
void _writeMedia(StringBuffer out, DVSemanticNode node, String? label) {
  final Map<String, Object?> media = node.media!;
  final String name = label ?? (node.role == 'camera' ? 'Camera' : 'Player');
  final String attributeName = _attribute.convert(name);
  if (node.role == 'camera') {
    out.writeln('<figure role="group" aria-label="$attributeName">'
        '<figcaption>${_text.convert(name)}: the live picture needs '
        'JavaScript and permission to use the camera.</figcaption></figure>');
    return;
  }
  final String tag = node.role == 'audio' ? 'audio' : 'video';
  final String? src = _safeSource(media['src']);
  if (src == null) {
    out.writeln('<figure role="img" aria-label="$attributeName">'
        '<figcaption>${_text.convert(name)}</figcaption></figure>');
    return;
  }
  final String? poster = _safeSource(media['poster']);
  final StringBuffer element = StringBuffer(
      '<$tag controls preload="metadata" src="${_attribute.convert(src)}"');
  if (poster != null && tag == 'video') {
    element.write(' poster="${_attribute.convert(poster)}"');
  }
  element.write(' aria-label="$attributeName">');
  final Object? tracks = media['tracks'];
  if (tracks is List) {
    for (final Object? track in tracks) {
      if (track is! Map) continue;
      final String? trackSrc = _safeSource(track['src']);
      if (trackSrc == null) continue;
      final String lang = _attribute.convert('${track['srclang'] ?? ''}');
      final String trackLabel =
          _attribute.convert('${track['label'] ?? track['srclang'] ?? ''}');
      element.write('<track kind="captions" srclang="$lang" '
          'label="$trackLabel" src="${_attribute.convert(trackSrc)}">');
    }
  }
  // For a browser that cannot play it: the file itself.
  element.write('<a href="${_attribute.convert(src)}">'
      '${_text.convert(name)}</a></$tag>');
  out.writeln(element);
}

/// A text field, as an input a person can type into before Flutter has run;
/// see `document_fields.dart` in dartvel_core, which Studio's own documents
/// share.
void _writeField(StringBuffer out, String type, String label, int number,
        {String? inputMode, String? autocomplete, bool smsCode = false}) =>
    out.writeln(dvDocumentField(
        type: type,
        label: label,
        id: 'dv-field-$number',
        inputMode: inputMode,
        autocomplete: autocomplete,
        smsCode: smsCode));

/// ` title="..." aria-label="..."` for [name].
/// ` target="_blank" rel="noopener"` for a link that leaves the site, as the
/// running app opens it (link_interception.dart in dartvel_flutter: leaving
/// the site belongs in its own tab). A page of this site is a relative path
/// and stays in this tab; mailto: and tel: are not navigations. `noopener`
/// so the other site gets no handle on this page.
String _newTab(String href) {
  final Uri? destination = Uri.tryParse(href.trim());
  if (destination == null || (destination.scheme != 'https' && destination.scheme != 'http')) return '';
  final bool Function(String host)? own = _ownHost;
  if (own != null && own(destination.host.toLowerCase())) return '';
  return ' target="_blank" rel="noopener"';
}

String _nameAttributes(String name) {
  final String escaped = _attribute.convert(name);
  return ' title="$escaped" aria-label="$escaped"';
}

/// The text of a subtree, for a node whose own label is empty.
String _flatten(List<DVSemanticNode> nodes) => _text.convert(_flattenRaw(nodes));

String _flattenRaw(List<DVSemanticNode> nodes) {
  final parts = <String>[];
  void walk(List<DVSemanticNode> current) {
    for (final DVSemanticNode node in current) {
      final String? label = node.label?.trim();
      if (label != null && label.isNotEmpty) parts.add(label);
      walk(node.children);
    }
  }

  walk(nodes);
  final StringBuffer out = StringBuffer();
  String? before;
  for (final String part in parts) {
    if (before != null && dvSpaceBetween(before, part)) out.write(' ');
    out.write(part);
    before = part;
  }
  return out.toString().trim();
}

/// The pieces of a sentence: [node]'s own label, then each child's text or
/// link, joined the way the sentence reads.
String _sentence(DVSemanticNode node) {
  final List<(String words, String html)> pieces = <(String, String)>[];
  final String? own = node.label?.trim();
  if (own != null && own.isNotEmpty) pieces.add((own, _text.convert(own)));
  for (final DVSemanticNode child in node.children) {
    final String? label = child.label?.trim();
    final String words = label != null && label.isNotEmpty
        ? label
        : _flattenRaw(child.children);
    if (words.isEmpty) continue;
    final String? href = child.href;
    pieces.add((
      words,
      href != null && href.isNotEmpty
          ? '<a href="${_attribute.convert(href)}"${child.sameTab ? '' : _newTab(href)}${_nameAttributes(words)}>'
                '${_text.convert(words)}</a>'
          : _text.convert(words),
    ));
  }
  final StringBuffer out = StringBuffer();
  String? before;
  for (final (String words, String html) in pieces) {
    if (before != null && dvSpaceBetween(before, words)) out.write(' ');
    out.write(html);
    before = words;
  }
  return out.toString();
}

/// Marks that close what comes before them: written straight after it, as
/// in "a free quote." and "privacy policy,".
final RegExp _closing = RegExp('^[.,;:!?)\\]}…%”’»›]');

/// Marks that open what comes after them: "(see the docs)".
final RegExp _opening = RegExp('[(\\[{“‘«‹]\$');

/// Whether two pieces of one sentence, each trimmed, are read with a space
/// between them: always, except before a closing mark and after an opening
/// one. Words are never glued -- only punctuation decides.
bool dvSpaceBetween(String before, String after) =>
    !_closing.hasMatch(after) && !_opening.hasMatch(before);
