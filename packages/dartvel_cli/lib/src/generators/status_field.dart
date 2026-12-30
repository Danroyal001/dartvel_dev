/// `@DVModel.statusField(waiting: ..., actions: {...})`, read from a model's
/// source: which field says where a record is in a review, the value it
/// holds while it waits, and the one-click actions Studio offers.
library;

import 'annotation_args.dart';

/// The status field [classBody] declares, or null when it declares none.
///
/// [otherAnnotations] is the generator's pattern for annotations standing
/// between this one and the field. Only literals are read; anything else is
/// handed to [refuse], because a status field the generator skipped is a
/// moderation queue that silently never appears.
({String field, String waiting, Map<String, String> actions})?
    dvModelStatusField(
  String classBody, {
  required String otherAnnotations,
  required Never Function(String message) refuse,
}) {
  const String name = 'DVModel.statusField';
  final String? raw = dvAnnotationArgs(classBody, name);
  if (raw == null) return null;
  // A map literal's type arguments hold a comma the argument splitter would
  // split on.
  final String args =
      raw.replaceAll(RegExp(r'<\s*String\s*,\s*String\s*>'), '');
  final RegExpMatch? declared = RegExp(
    '@DVModel\\.statusField\\s*\\(\\s*\\)\\s*'
    '${otherAnnotations}final\\s+.+?\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
    dotAll: true,
  ).firstMatch(dvMaskAnnotationArgs(classBody, name));
  if (declared == null) {
    refuse('@DVModel.statusField(...) is not on a field the generator can read');
  }
  String? waiting;
  final Map<String, String> actions = <String, String>{};
  final RegExp literal = RegExp(r'''^\s*(?:'([^'\\]*)'|"([^"\\]*)")\s*$''');
  for (final String part in dvSplitArgs(args)) {
    final int colon = part.indexOf(':');
    final String key = colon < 0 ? '' : part.substring(0, colon).trim();
    final String value = colon < 0 ? part : part.substring(colon + 1).trim();
    switch (key) {
      case 'waiting':
        final RegExpMatch? text = literal.firstMatch(value);
        if (text == null) {
          refuse('@DVModel.statusField(waiting: $value): write the value as a '
              'string literal, which the generator reads');
        }
        waiting = text.group(1) ?? text.group(2);
      case 'actions':
        final int open = value.indexOf('{');
        if (open < 0 || !value.endsWith('}')) {
          refuse('@DVModel.statusField(actions: $value): write the actions as '
              "a map literal of labels and values, {'Approve': 'approved'}");
        }
        for (final String entry
            in dvSplitArgs(value.substring(open + 1, value.length - 1))) {
          final List<String> sides = dvSplitArgs(entry.replaceFirst(
              RegExp(r'''(?<=['"])\s*:\s*(?=['"])'''), ','));
          final RegExpMatch? label =
              sides.length == 2 ? literal.firstMatch(sides[0]) : null;
          final RegExpMatch? set =
              sides.length == 2 ? literal.firstMatch(sides[1]) : null;
          if (label == null || set == null) {
            refuse('@DVModel.statusField: the action "$entry" is not a label '
                'and a value, both string literals');
          }
          actions[label.group(1) ?? label.group(2)!] = set.group(1) ?? set.group(2)!;
        }
      default:
        refuse('@DVModel.statusField: "${part.trim()}" is not waiting: or '
            'actions:');
    }
  }
  if (waiting == null) {
    refuse('@DVModel.statusField needs waiting:, the value a record holds '
        'while it waits');
  }
  return (field: declared.group(1)!, waiting: waiting, actions: actions);
}

/// [text] as a single-quoted Dart string literal, escaped for generated code.
String dvDartString(String text) =>
    "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n')}'";
