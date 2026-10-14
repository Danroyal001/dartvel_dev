/// Flutter taking over from the server-rendered document, in place.
///
/// Every page arrives as a real document -- visible, in the application's
/// theme, already scrolled, focused and typed into by the time the
/// application has loaded. The handover is the moment Flutter becomes the
/// page, and a reader should notice nothing: not a flash, not a jump back to
/// the top, not a lost cursor or a lost word.
///
/// The browser half (`document_handover_web.dart`) decides when Flutter is
/// showing the route the document describes, asks the document's own script
/// for the reader's place, and fades the document out. This half is what
/// Flutter does with the place: scroll the same paragraph to the same height,
/// put the focus on the same control, put what was typed into the same
/// fields, and press the button that was pressed while the application was
/// loading. Nothing here needs a browser, which is why it is here.
library;

import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' show dvFindMatch, dvFindNormalize;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../find/find_in_page.dart';

/// Where the reader was in the document when Flutter took over.
class DVHandoverState {
  const DVHandoverState({
    this.anchorText,
    this.anchorOffset,
    this.anchorView,
    this.focusLabel,
    this.focusHref,
    this.focusField,
    this.selectionStart,
    this.selectionEnd,
    this.fields = const <String, String>{},
    this.pending,
  });

  /// Read what the document's handover script hands over, as JSON.
  factory DVHandoverState.fromJson(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      return const DVHandoverState();
    }
    if (decoded is! Map) return const DVHandoverState();
    final Object? anchor = decoded['anchor'];
    final Object? focus = decoded['focus'];
    final Map<Object?, Object?> anchorMap =
        anchor is Map ? anchor : const <Object?, Object?>{};
    final Map<Object?, Object?> focusMap =
        focus is Map ? focus : const <Object?, Object?>{};
    final bool focusIsField =
        focusMap['tag'] == 'input' || focusMap['tag'] == 'textarea';
    return DVHandoverState(
      anchorText: anchorMap['text'] as String?,
      anchorOffset: (anchorMap['offset'] as num?)?.toDouble(),
      anchorView: (anchorMap['view'] as num?)?.toDouble(),
      focusLabel: focusIsField ? null : focusMap['label'] as String?,
      focusHref: focusMap['href'] as String?,
      focusField: focusIsField ? focusMap['label'] as String? : null,
      selectionStart: (focusMap['start'] as num?)?.toInt(),
      selectionEnd: (focusMap['end'] as num?)?.toInt(),
      fields: <String, String>{
        for (final Object? field
            in (decoded['fields'] as List<Object?>?) ?? const <Object?>[])
          if (field is Map &&
              field['label'] is String &&
              field['value'] is String)
            field['label']! as String: field['value']! as String,
      },
      pending: decoded['pending'] as String?,
    );
  }

  /// The text of the first paragraph at the top of the screen, when the
  /// reader had scrolled.
  final String? anchorText;

  /// How far below the top of the screen that paragraph's top was.
  final double? anchorOffset;

  /// How tall the screen was.
  final double? anchorView;

  /// The name of the focused link or button.
  final String? focusLabel;
  final String? focusHref;

  /// The label of the focused field.
  final String? focusField;
  final int? selectionStart;
  final int? selectionEnd;

  /// What was typed into each field, by its label.
  final Map<String, String> fields;

  /// The name of a control pressed before the application could answer it.
  final String? pending;
}

/// Carries the reader's place from the document into the application.
///
/// The fields first, so a focused field has its words before it takes the
/// caret; then the scroll, so the focused control is where the reader left
/// it; then the focus; and the waiting press last, on a page in its final
/// state.
void dvRestoreHandover(DVHandoverState state) {
  final Element? root = WidgetsBinding.instance.rootElement;
  if (root == null) return;
  _restoreFields(root, state);
  _restoreScroll(state);
  _restoreFocus(root, state);
  final String? pending = state.pending;
  if (pending != null && pending.trim().isNotEmpty) {
    _perform(SemanticsAction.tap, (SemanticsNode node) {
      return node.getSemanticsData().hasAction(SemanticsAction.tap) &&
          _sameName(node.label, pending);
    });
  }
}

/// How much of [documentTexts] Flutter has drawn: the share of the
/// document's paragraphs (normalised) that some drawn paragraph contains or
/// is contained in. 1 when the document says nothing.
///
/// What the page shell waits on before handing over: the first frame of a
/// route is often its loading state, and handing over to a spinner is a
/// flash from the page to no page.
double dvHandoverCoverage(List<String> documentTexts, List<String> drawn) {
  final List<String> wanted = <String>[
    for (final String text in documentTexts)
      if (dvFindNormalize(text).length >= 3) dvFindNormalize(text),
  ];
  if (wanted.isEmpty) return 1;
  final List<String> have = <String>[
    for (final String text in drawn)
      if (dvFindNormalize(text).isNotEmpty) dvFindNormalize(text),
  ];
  int found = 0;
  for (final String text in wanted) {
    if (have.any((String h) => h.contains(text) || text.contains(h) && h.length >= 3)) {
      found++;
    }
  }
  return found / wanted.length;
}

bool _sameName(String a, String b) =>
    dvFindNormalize(a) == dvFindNormalize(b);

/// The label a text field is announced by: its decoration's label, or its
/// hint when it has no label. What the build's capture wrote as the
/// document field's name, because it read the same semantics.
String? _fieldLabel(TextField field) {
  final InputDecoration? decoration = field.decoration;
  return decoration?.labelText ??
      decoration?.hintText ??
      decoration?.semanticCounterText;
}

/// Each text field Flutter has built, by label, with its editable text.
Map<String, EditableTextState> _fieldsByLabel(Element root) {
  final Map<String, EditableTextState> fields = <String, EditableTextState>{};
  void visit(Element element, String? label) {
    String? current = label;
    final Widget widget = element.widget;
    if (widget is TextField) current = _fieldLabel(widget);
    if (element is StatefulElement && element.state is EditableTextState) {
      if (current != null) {
        fields.putIfAbsent(
            dvFindNormalize(current), () => element.state as EditableTextState);
      }
      current = null;
    }
    element.visitChildElements((Element child) => visit(child, current));
  }

  visit(root, null);
  return fields;
}

void _restoreFields(Element root, DVHandoverState state) {
  if (state.fields.isEmpty && state.focusField == null) return;
  final Map<String, EditableTextState> fields = _fieldsByLabel(root);
  for (final MapEntry<String, String> typed in state.fields.entries) {
    final EditableTextState? field = fields[dvFindNormalize(typed.key)];
    if (field == null) continue;
    final TextEditingController controller = field.widget.controller;
    // A field that took its words over itself when it was built (a Dartvel
    // form, the Studio sign-in) has the start of what is in the document
    // now; anything else Flutter has in it is the application's and stays.
    if (controller.text.isNotEmpty && !typed.value.startsWith(controller.text)) {
      continue;
    }
    controller.value = TextEditingValue(
      text: typed.value,
      selection: TextSelection.collapsed(offset: typed.value.length),
    );
  }
}

void _restoreScroll(DVHandoverState state) {
  final String? text = state.anchorText;
  if (text == null || text.trim().isEmpty) return;
  final List<DVFoundParagraph> found = DVFindInPage.paragraphs();
  final int? index = dvFindMatch(
    text,
    <String>[for (final DVFoundParagraph p in found) p.block.text],
  );
  if (index == null) return;
  final BuildContext target = found[index].context;
  final RenderObject? box = target.findRenderObject();
  final ScrollableState? scrollable = Scrollable.maybeOf(target);
  if (box is! RenderBox || !box.hasSize || scrollable == null) return;
  final double view = scrollable.position.viewportDimension;
  final double offset = state.anchorOffset ?? 0;
  final double room = view - box.size.height;
  // ensureVisible puts the target's top at alignment * (viewport - target):
  // solved for the height the paragraph sat at in the document.
  final double alignment = room <= 0 ? 0 : (offset / room).clamp(0.0, 1.0);
  Scrollable.ensureVisible(target, alignment: alignment);
}

void _restoreFocus(Element root, DVHandoverState state) {
  final String? field = state.focusField;
  if (field != null) {
    final EditableTextState? editable =
        _fieldsByLabel(root)[dvFindNormalize(field)];
    if (editable == null) return;
    editable.widget.focusNode.requestFocus();
    final int length = editable.widget.controller.text.length;
    final int start = (state.selectionStart ?? length).clamp(0, length);
    final int end = (state.selectionEnd ?? start).clamp(0, length);
    editable.widget.controller.selection =
        TextSelection(baseOffset: start, extentOffset: end);
    return;
  }
  final String? label = state.focusLabel;
  if (label == null || label.trim().isEmpty) return;
  _perform(SemanticsAction.focus, (SemanticsNode node) {
    final SemanticsData data = node.getSemanticsData();
    if (!data.hasAction(SemanticsAction.focus)) return false;
    if (!_sameName(data.label, label) && !_sameName(data.tooltip, label)) {
      return false;
    }
    final String? href = state.focusHref;
    return href == null || data.linkUrl == null || data.linkUrl.toString() == href;
  });
}

/// Performs [action] on the first semantics node, in tree order, that
/// [matches] accepts, in any view. False when none does.
bool _perform(SemanticsAction action, bool Function(SemanticsNode) matches) {
  for (final RenderView view in RendererBinding.instance.renderViews) {
    final SemanticsOwner? owner = view.owner?.semanticsOwner;
    final SemanticsNode? rootNode = owner?.rootSemanticsNode;
    if (owner == null || rootNode == null) continue;
    SemanticsNode? hit;
    bool visit(SemanticsNode node) {
      if (hit != null) return false;
      if (matches(node)) {
        hit = node;
        return false;
      }
      node.visitChildren(visit);
      return hit == null;
    }

    visit(rootNode);
    final SemanticsNode? node = hit;
    if (node != null) {
      owner.performAction(node.id, action);
      return true;
    }
  }
  return false;
}
