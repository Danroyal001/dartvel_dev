/// What a backend function declares about the validation of its inputs:
/// `@DVBackendFunction(rules: {...}, messages: {...}, attributes: {...})`.
///
/// The three arguments are constants, so the generated route carries them over
/// as the source text they were written as, `DVRule.email` staying
/// `DVRule.email` (qualified for the routes file). The generator reads only
/// enough of them to refuse what could never run: a key that names no
/// parameter is a rule that would check nothing, and a check that silently
/// checks nothing is how an input ends up trusted.
library;

import 'annotation_args.dart';
import 'model_rules.dart' show dvDartStringLiteral;

/// The validation a function declared, as source for the generated route.
class DVFunctionValidation {
  const DVFunctionValidation({
    this.rules = '',
    this.messages = '',
    this.attributes = '',
    this.ruleKeys = const <String>[],
  });

  /// `const <String, List<core.DVRule>>{...}`, or empty.
  final String rules;

  /// `const <String, String>{...}`, or empty.
  final String messages;

  /// `const <String, String>{...}`, or empty.
  final String attributes;

  /// The keys of [rules], as written.
  final List<String> ruleKeys;

  /// Whether the function declared nothing.
  bool get isEmpty => rules.isEmpty && messages.isEmpty && attributes.isEmpty;
}

/// The validation [source]'s `@DVBackendFunction` declares, checked against
/// the function's [parameters]. [rel] names the file in a refusal.
DVFunctionValidation dvBackendValidationFromSource(
  String source, {
  required String rel,
  required List<String> parameters,
}) {
  final String? args = dvAnnotationArgs(source, 'DVBackendFunction');
  if (args == null) return const DVFunctionValidation();
  String? read(String name) {
    for (final String part in dvSplitArgs(args)) {
      final int colon = part.indexOf(':');
      if (colon < 0) continue;
      if (part.substring(0, colon).trim() == name) return part.substring(colon + 1).trim();
    }
    return null;
  }

  String qualified(String text) =>
      text.replaceAllMapped(RegExp(r'(?<![\w.])DVRule\b'), (Match m) => 'core.DVRule');

  final String? rules = read('rules');
  final String? messages = read('messages');
  final String? attributes = read('attributes');
  final List<String> keys = <String>[];
  if (rules != null) {
    if (!rules.startsWith('{') || !rules.endsWith('}')) {
      throw StateError(
        '$rel declares @DVBackendFunction(rules: $rules). Write it as a map '
        "from a parameter name to its rules, such as rules: {'email': "
        '[DVRule.required, DVRule.email]}, so the build can check the names.',
      );
    }
    for (final String entry in dvSplitArgs(rules.substring(1, rules.length - 1))) {
      final int colon = entry.indexOf(':');
      final String? key = colon < 0 ? null : dvDartStringLiteral(entry.substring(0, colon));
      if (key == null) {
        throw StateError(
          "$rel declares a rules entry '${entry.trim()}' that does not start "
          "with a string key. Write 'parameter': [DVRule.required].",
        );
      }
      final String root = key.split('.').first;
      if (!parameters.contains(root)) {
        throw StateError(
          "$rel declares rules for '$key', but the function has no parameter "
          "'$root' (it has ${parameters.isEmpty ? 'none' : parameters.join(', ')}). "
          'A rule on a name that is not an input checks nothing.',
        );
      }
      keys.add(key);
    }
  }
  return DVFunctionValidation(
    rules: rules == null ? '' : 'const <String, List<core.DVRule>>${qualified(rules)}',
    messages: messages == null ? '' : 'const <String, String>$messages',
    attributes: attributes == null ? '' : 'const <String, String>$attributes',
    ruleKeys: keys,
  );
}
