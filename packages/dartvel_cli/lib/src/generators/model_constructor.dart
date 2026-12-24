/// How a data model's input takes each of its fields.
library;

/// How the input's constructor takes each field: whether it is required and
/// the default it declares, by field name.
///
/// Read from the constructor of [sourceClassName] in [source] -- the primary
/// constructor as `dvDesugarPrimaryConstructors` rewrites it, or one written
/// out by hand. The generated class takes each field the same way, so
/// `Product(slug: 's', name: 'n')` builds with the declared `priceCents = 0`
/// rather than refusing for want of it. A field the constructor does not
/// mention is taken as required.
Map<String, ({bool required, String? defaultValue})>
    dvModelConstructorParameters(String source, String sourceClassName) {
  final Map<String, ({bool required, String? defaultValue})> out =
      <String, ({bool required, String? defaultValue})>{};
  final RegExp constructor = RegExp(
    '(?<![A-Za-z0-9_\$.])${RegExp.escape(sourceClassName)}\\s*\\(',
  );
  for (final RegExpMatch m in constructor.allMatches(source)) {
    final String lead = source.substring(0, m.start).trimRight();
    // `class _Product(` is a primary constructor the rewrite did not reach,
    // and `= _Product(` or `new _Product(` is a call, not a declaration.
    if (lead.endsWith('class') ||
        lead.endsWith('new') ||
        lead.endsWith('=') ||
        lead.endsWith('return')) {
      continue;
    }
    final int end = _closing(source, m.end - 1);
    if (end < 0) return out;
    for (final String raw in _topLevelParts(source.substring(m.end, end))) {
      final String text = raw.trim();
      final RegExpMatch? field =
          RegExp(r'\bthis\.([A-Za-z_][A-Za-z0-9_]*)').firstMatch(text);
      if (field == null) continue;
      final int equals = text.indexOf('=', field.end);
      out[field.group(1)!] = (
        required: RegExp(r'(?:^|\s)required\s').hasMatch(' $text'),
        defaultValue: equals < 0 ? null : text.substring(equals + 1).trim(),
      );
    }
    return out;
  }
  return out;
}

/// The index of the parenthesis closing the one at [open], or -1.
int _closing(String source, int open) {
  int depth = 0;
  String? quote;
  for (int i = open; i < source.length; i++) {
    final String c = source[i];
    if (quote != null) {
      if (c == quote && source[i - 1] != r'\') quote = null;
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if (c == '(') {
      depth++;
    } else if (c == ')') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

/// [list] split at the commas between parameters, with the braces or
/// brackets that open a named or optional section taken off.
List<String> _topLevelParts(String list) {
  final List<String> parts = <String>[];
  final StringBuffer part = StringBuffer();
  int depth = 0;
  String? quote;
  for (int i = 0; i < list.length; i++) {
    final String c = list[i];
    if (quote != null) {
      part.write(c);
      if (c == quote && list[i - 1] != r'\') quote = null;
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
      part.write(c);
      continue;
    }
    final bool opening = c == '(' || c == '[' || c == '{' || c == '<';
    final bool closing = c == ')' || c == ']' || c == '}' || c == '>';
    // The section's own bracket: at depth zero, before anything else of a
    // parameter, or after the last one.
    if ((c == '{' || c == '[') && depth == 0 && part.toString().trim().isEmpty) {
      continue;
    }
    if ((c == '}' || c == ']') && depth == 0) continue;
    if (opening) depth++;
    if (closing) depth--;
    if (c == ',' && depth == 0) {
      parts.add(part.toString());
      part.clear();
      continue;
    }
    part.write(c);
  }
  parts.add(part.toString());
  return parts.where((String p) => p.trim().isNotEmpty).toList();
}
