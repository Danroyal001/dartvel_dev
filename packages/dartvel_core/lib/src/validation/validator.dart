/// Runs a rule set over an input and reports what it refused.
library;

import 'dart:async';
import 'dart:convert';

import '../admin/studio_model_schema.dart' show DVModelRuleError, dvStudioFieldLabel;
import '../http/refusal.dart';
import 'error_bag.dart';
import 'messages.dart';
import 'rule.dart';

export 'error_bag.dart';
export 'messages.dart';
export 'rule.dart';

/// What a validation concluded.
final class DVValidationResult {
  /// For the validator.
  const DVValidationResult(this.errors, this.validated);

  /// What was refused, by field.
  final DVErrorBag errors;

  /// The input narrowed to the fields that had rules and met them, in the
  /// shape it arrived in. A field nobody wrote a rule for is not here, so a
  /// request cannot slip `isAdmin: true` past a rule set that never named it.
  /// Meaningful when [passes].
  final Map<String, Object?> validated;

  /// Whether a rule refused something.
  bool get fails => errors.isNotEmpty;

  /// Whether every rule was met.
  bool get passes => errors.isEmpty;

  /// Throws [DVValidationFailed] when a rule refused something.
  void throwIfFailed() {
    if (fails) throw DVValidationFailed(errors);
  }
}

/// A request a rule set refused, with every field's messages.
///
/// A [DVRefusal], so a generated backend route already answers it: status
/// 422, content type JSON and a body of
/// `{"error": "<first message> (and N more errors)", "errors": {"field": ["message"]}}`.
/// `error` keeps the shape every refusal has, so a client that knows nothing
/// of validation still has a sentence to show; `errors` is what a form reads.
/// The generated client hears it as a [DVValidationException].
class DVValidationFailed extends DVRefusal {
  /// Refuses with [errors], which must not be empty.
  DVValidationFailed(this.errors)
      : assert(errors.isNotEmpty, 'a validation failure carries at least one message'),
        super(_summary(errors));

  /// What was refused, by field.
  final DVErrorBag errors;

  static String _summary(DVErrorBag errors) {
    if (errors.isEmpty) return 'The given data was invalid.';
    final int more = errors.count - 1;
    final String first = errors.all.first;
    return more == 0 ? first : '$first (and $more more error${more == 1 ? '' : 's'})';
  }

  @override
  String get responseBody => jsonEncode(<String, Object?>{
        'error': message,
        'errors': errors.toJson(),
      });

  @override
  String toString() => 'DVValidationFailed($message)';
}

/// The model a rule that touches the database asks, registered by every
/// generated data model so that `DVRule.unique(User)` and `DVRule.exists(User)`
/// never name a table.
final class DVModelProbe {
  /// A probe over one model.
  const DVModelProbe({required this.key, required this.has});

  /// The model's key field.
  final String key;

  /// Whether a record whose [field] holds [value] exists, leaving out the
  /// record whose key is [exceptKey].
  final Future<bool> Function(String field, Object? value, {Object? exceptKey}) has;
}

final Map<Type, DVModelProbe> _probes = <Type, DVModelProbe>{};
final Map<Type, DVModelRules> _modelRules = <Type, DVModelRules>{};
final Map<String, DVRule> _named = <String, DVRule>{};

/// Registers [probe] as how `unique` and `exists` ask [Model]. Generated.
void dvRegisterModelProbe<Model>(DVModelProbe probe) => _probes[Model] = probe;

/// Forgets [Model]'s probe.
void dvForgetModelProbe<Model>() => _probes.remove(Model);

/// The probe registered for [model], or null.
DVModelProbe? dvModelProbeFor(Type model) => _probes[model];

/// The rule registered under [name], or null.
DVRule? dvNamedRule(String name) => _named[name];

/// The rules, label and messages of one field.
final class DVFieldRules {
  /// A field's [rules].
  const DVFieldRules(
    this.rules, {
    this.label,
    this.messages = const <String, String>{},
  });

  /// The rules, in the order they run.
  final List<DVRule> rules;

  /// What a message calls the field instead of its name (`date of birth`).
  final String? label;

  /// Messages for this field, by rule (`required`, `min.string`).
  final Map<String, String> messages;
}

/// Everything a data model declares about its values: the rules of each field.
///
/// Generated from the model's `@DVModel.validate(...)` annotations. The same
/// set is checked when the model is saved and when a backend function takes
/// the model as a parameter, so a request body is held to what the database
/// layer would hold it to, whether or not the client checked.
final class DVModelRules {
  /// The rules of [model]'s [fields], by field name.
  const DVModelRules({
    required this.model,
    required this.fields,
    this.key,
    this.type,
    this.id,
  });

  /// The model's name, for messages.
  final String model;

  /// The name Studio lists the model under when it is not [model]: a
  /// module's model is `<module>.<Model>` (`blog.BlogPost`).
  final String? id;

  /// The rules of each field.
  final Map<String, DVFieldRules> fields;

  /// The model's key field, so `unique` can leave the record being saved out.
  final String? key;

  /// The model's type.
  final Type? type;

  /// Checks [values], by field name, and throws [DVModelRuleError] with every
  /// refused field when a rule is not met.
  Future<void> check(Map<String, Object?> values, {String? locale}) async {
    final DVErrorBag errors = await validate(values, locale: locale);
    if (errors.isNotEmpty) throw DVModelRuleError.fromBag(model, errors);
  }

  /// What [values] break, by field; empty when every rule is met.
  Future<DVErrorBag> validate(Map<String, Object?> values, {String? locale}) async {
    final DVValidationResult result = await dvValidate(
      values,
      <String, List<DVRule>>{
        for (final MapEntry<String, DVFieldRules> field in fields.entries)
          field.key: field.value.rules,
      },
      messages: <String, String>{
        for (final MapEntry<String, DVFieldRules> field in fields.entries)
          for (final MapEntry<String, String> message in field.value.messages.entries)
            '${field.key}.${message.key}': message.value,
      },
      // A field with no label of its own is called what the form above it
      // shows (publishAt is Publish at), never its name in code.
      attributes: <String, String>{
        for (final MapEntry<String, DVFieldRules> field in fields.entries)
          field.key: field.value.label ?? dvStudioFieldLabel(field.key),
      },
      locale: locale,
      modelType: type,
      keyField: key,
    );
    return result.errors;
  }
}

/// Registers [rules] as the rules of [Model]. Generated.
void dvRegisterModelRules<Model>(DVModelRules rules) => _modelRules[Model] = rules;

/// Forgets [Model]'s rules.
void dvForgetModelRules<Model>() => _modelRules.remove(Model);

/// The rules registered for the model Studio lists as [id] (`Article`, or
/// `blog.BlogPost` for a module's model), or null when it declares none.
///
/// A module's model generated before rules carried their [DVModelRules.id]
/// is found by its bare name, when no other registered model has it.
DVModelRules? dvModelRulesFor(String id) {
  for (final DVModelRules rules in _modelRules.values) {
    if ((rules.id ?? rules.model) == id) return rules;
  }
  final int dot = id.lastIndexOf('.');
  if (dot == -1) return null;
  final String bare = id.substring(dot + 1);
  final List<DVModelRules> named = <DVModelRules>[
    for (final DVModelRules rules in _modelRules.values)
      if (rules.id == null && rules.model == bare) rules,
  ];
  return named.length == 1 ? named.single : null;
}

/// Checks [input] against the rules registered for [model], when it has any:
/// the check a generated route makes on a request body that decodes to a
/// model, so the server holds every call to the model's rules whatever the
/// client did. Throws [DVModelRuleError] (a [DVValidationFailed]).
Future<void> dvValidateModelInput(
  Type model,
  Map<String, Object?> input, {
  String? locale,
}) async {
  final DVModelRules? rules = _modelRules[model];
  if (rules == null) return;
  await DVModelRules(
    model: rules.model,
    fields: rules.fields,
    key: rules.key,
    type: model,
  ).check(input, locale: locale);
}

/// A request input that is a data model: the type, what was sent for it, and
/// the path it was sent under (empty when the fields are the body itself).
final class DVModelInput {
  /// [values] sent for [model], under [prefix].
  const DVModelInput(this.model, this.values, {this.prefix = ''});

  /// The generated model the input decodes to.
  final Type model;

  /// What was sent, by field name.
  final Map<String, Object?> values;

  /// `address` when the model was sent as `{"address": {...}}`, so a refused
  /// field is named `address.zip`.
  final String prefix;
}

/// The check a generated backend route makes before it calls the function.
///
/// [input] is what the request carried for each parameter, as it arrived
/// (text from a query string, a decoded JSON value from a body), checked
/// against the function's [rules]; each of [models] is checked against that
/// model's own rules. Everything refused is reported together: one
/// [DVValidationFailed], status 422, whatever [acceptLanguage] says the reader
/// speaks. [typeRules] are the rules a parameter's declared type implies; they
/// run before [rules].
///
/// [required] names the parameters the function cannot do without and that are
/// not text (`int count`, not `int? count` and not `int count = 1`): a missing,
/// null or blank value is refused as `required`, where it used to arrive as 0.
/// [given] is the same for a text parameter, where the empty string is a value
/// and only a missing one is refused. A function that wrote its own presence
/// rule for a parameter (`required`, `nullable`, `sometimes`...) is trusted to
/// have meant it, and the type's is not asked as well.
Future<void> dvValidateRequest(
  Map<String, Object?> input,
  Map<String, List<DVRule>> rules, {
  List<String> required = const <String>[],
  List<String> given = const <String>[],
  Map<String, List<DVRule>> typeRules = const <String, List<DVRule>>{},
  Map<String, String> messages = const <String, String>{},
  Map<String, String> attributes = const <String, String>{},
  String? acceptLanguage,
  List<DVModelInput> models = const <DVModelInput>[],
}) async {
  final String? locale = DVValidationMessages.negotiate(acceptLanguage);
  final Map<String, List<String>> refused = <String, List<String>>{};
  void add(DVErrorBag bag, String prefix) {
    for (final String field in bag.fields) {
      refused.putIfAbsent(prefix.isEmpty ? field : '$prefix.$field', () => <String>[]).addAll(bag.get(field));
    }
  }

  // The rules the parameter's type implies run first, so `DVRule.integer` puts
  // the numeric reading on a `min` that follows.
  bool declaresPresence(String field) => (rules[field] ?? const <DVRule>[]).any(
        (DVRule rule) => rule.implicit || rule.key == 'nullable' || rule.key == 'sometimes',
      );
  final Map<String, DVRule> presence = <String, DVRule>{
    for (final String field in given) if (!declaresPresence(field)) field: DVRule.given,
    for (final String field in required) if (!declaresPresence(field)) field: DVRule.required,
  };
  final Map<String, List<DVRule>> merged = <String, List<DVRule>>{
    for (final String field in <String>{...presence.keys, ...typeRules.keys, ...rules.keys})
      field: <DVRule>[
        if (presence[field] != null) presence[field]!,
        ...?typeRules[field],
        ...?rules[field],
      ],
  };
  if (merged.isNotEmpty) {
    add(
      (await dvValidate(input, merged, messages: messages, attributes: attributes, locale: locale)).errors,
      '',
    );
  }
  for (final DVModelInput model in models) {
    final DVModelRules? declared = _modelRules[model.model];
    if (declared == null) continue;
    add(await declared.validate(model.values, locale: locale), model.prefix);
  }
  if (refused.isNotEmpty) throw DVValidationFailed(DVErrorBag(refused));
}

/// Runs [rules] over [data].
///
/// [rules] is keyed by field path. `address.zip` reaches into a map,
/// `items.0.sku` into a list, and `items.*.sku` every element of one; the
/// messages name the element that failed (`items.1.sku`). Each field's rules
/// run in order, every one that fails adds its message, and a [DVRule.bail]
/// stops the field at the first.
///
/// [messages] override the wording, most specific first: `field.rule`, then
/// `rule.type`, then `rule`. [attributes] rename a field in a message.
/// [locale] picks the language from [DVValidationMessages].
Future<DVValidationResult> dvValidate(
  Map<String, Object?> data,
  Map<String, List<DVRule>> rules, {
  Map<String, String> messages = const <String, String>{},
  Map<String, String> attributes = const <String, String>{},
  String? locale,
  Type? modelType,
  String? keyField,
}) async {
  final _Run run = _Run(
    data: data,
    messages: messages,
    attributes: attributes,
    locale: locale,
    modelType: modelType,
    keyField: keyField,
  );
  for (final MapEntry<String, List<DVRule>> entry in rules.entries) {
    for (final String path in _expand(data, entry.key)) {
      await run.field(path, entry.key, entry.value);
    }
  }
  Object? validated = <String, Object?>{};
  for (final String path in run.passed) {
    if (run.failed.contains(path)) continue;
    validated = _merge(validated, data, path.split('.'));
  }
  return DVValidationResult(
    DVErrorBag(run.errors),
    (validated as Map<String, Object?>?) ?? <String, Object?>{},
  );
}

Object? _merge(Object? built, Object? source, List<String> segments) {
  if (segments.isEmpty) return source;
  final String segment = segments.first;
  final List<String> rest = segments.sublist(1);
  if (source is Map) {
    if (!source.containsKey(segment)) return built;
    final Map<String, Object?> map = built is Map<String, Object?> ? built : <String, Object?>{};
    map[segment] = _merge(map[segment], source[segment], rest);
    return map;
  }
  if (source is List) {
    final int? index = int.tryParse(segment);
    if (index == null || index < 0 || index >= source.length) return built;
    final List<Object?> list = built is List<Object?> ? built : <Object?>[];
    while (list.length <= index) {
      list.add(null);
    }
    list[index] = _merge(list[index], source[index], rest);
    return list;
  }
  return built;
}

Iterable<String> _expand(Map<String, Object?> data, String pattern) sync* {
  if (!pattern.contains('*')) {
    yield pattern;
    return;
  }
  yield* _expandFrom(data, '', pattern.split('.'));
}

Iterable<String> _expandFrom(Object? current, String prefix, List<String> segments) sync* {
  if (segments.isEmpty) {
    yield prefix;
    return;
  }
  final String segment = segments.first;
  final List<String> rest = segments.sublist(1);
  String join(String next) => prefix.isEmpty ? next : '$prefix.$next';
  if (segment == '*') {
    if (current is List) {
      for (int i = 0; i < current.length; i++) {
        yield* _expandFrom(current[i], join('$i'), rest);
      }
    } else if (current is Map) {
      for (final Object? key in current.keys) {
        yield* _expandFrom(current[key], join('$key'), rest);
      }
    }
    return;
  }
  final Object? next = dvValueAt(current, segment).value;
  yield* _expandFrom(next, join(segment), rest);
}

final class _Run {
  _Run({
    required this.data,
    required this.messages,
    required this.attributes,
    required this.locale,
    required this.modelType,
    required this.keyField,
  });

  final Map<String, Object?> data;
  final Map<String, String> messages;
  final Map<String, String> attributes;
  final String? locale;
  final Type? modelType;
  final String? keyField;

  final Map<String, List<String>> errors = <String, List<String>>{};
  final Set<String> passed = <String>{};
  final Set<String> failed = <String>{};

  Future<void> field(String path, String pattern, List<DVRule> declared) async {
    final ({bool found, Object? value}) at = dvValueAt(data, path);
    if (declared.any((DVRule r) => r.key == 'sometimes') && !at.found) return;
    final bool numeric = declared.any((DVRule r) => r.key == 'numeric' || r.key == 'integer');
    final bool bail = declared.any((DVRule r) => r.key == 'bail');
    final DVRuleContext context = DVRuleContext(
      field: path,
      pattern: pattern == path ? null : pattern,
      value: at.value,
      data: data,
      numeric: numeric,
      locale: locale,
      modelType: modelType,
      keyField: keyField,
    );
    final List<DVRule> queue = <DVRule>[...declared];
    bool hadRule = false;
    while (queue.isNotEmpty) {
      final DVRule rule = queue.removeAt(0);
      if (const <String>{'nullable', 'sometimes', 'bail'}.contains(rule.key)) {
        hadRule = true;
        continue;
      }
      final ({bool Function(DVRuleContext) condition, List<DVRule> rules})? conditional =
          dvConditionOf(rule);
      if (conditional != null) {
        hadRule = true;
        if (conditional.condition(context)) queue.insertAll(0, conditional.rules);
        continue;
      }
      hadRule = true;
      if (rule.key == 'each') {
        await _each(path, pattern, rule, context.value);
        continue;
      }
      if (rule.key == 'nested') {
        await _nested(path, pattern, rule);
        continue;
      }
      if (dvIsEmpty(context.value) && !rule.implicit) continue;
      final DVRuleFailure? failure = await rule.check(context);
      if (failure == null) continue;
      _add(path, pattern, failure);
      if (bail) break;
    }
    if (hadRule) (errors.containsKey(path) ? failed : passed).add(path);
  }

  Future<void> _each(String path, String pattern, DVRule rule, Object? value) async {
    if (value is! List) return;
    final List<DVRule> inner = rule.values.cast<DVRule>();
    for (int i = 0; i < value.length; i++) {
      await field('$path.$i', '$pattern.*', inner);
    }
  }

  Future<void> _nested(String path, String pattern, DVRule rule) async {
    final Map<String, List<DVRule>> inner =
        (rule.first! as Map).cast<String, List<DVRule>>();
    for (final MapEntry<String, List<DVRule>> entry in inner.entries) {
      for (final String sub in _expand(data, '$path.${entry.key}')) {
        await field(sub, '$pattern.${entry.key}', entry.value);
      }
    }
  }

  void _add(String path, String pattern, DVRuleFailure failure) {
    String name(String field) =>
        attributes[field] ?? attributes[_wild(field)] ?? field;
    final String key = failure.key;
    final String? type = failure.type;
    final String? configured = messages['$path.$key'] ??
        messages['$pattern.$key'] ??
        (type == null ? null : messages['$key.$type']) ??
        messages[key];
    final String template = configured ??
        failure.message ??
        (type == null ? null : DVValidationMessages.template('$key.$type', locale: locale)) ??
        DVValidationMessages.template(key, locale: locale) ??
        DVValidationMessages.template('invalid', locale: locale)!;
    final Map<String, Object?> parameters = <String, Object?>{
      'attribute': attributes[path] ?? attributes[pattern] ?? path,
      ...failure.parameters,
      if (failure.parameters['other'] is String)
        'other': name(failure.parameters['other']! as String),
    };
    errors
        .putIfAbsent(path, () => <String>[])
        .add(DVValidationMessages.fill(template, parameters));
  }

  static String _wild(String path) => path.replaceAll(RegExp(r'\.\d+(?=\.|$)'), '.*');
}

/// The validation layer: `DV.Validation`.
///
/// The same rules a data model field and a backend function parameter carry,
/// for input that is neither (a webhook body, a file's contents, a form
/// someone built by hand):
///
/// ```dart
/// final DVValidationResult result = await DV.Validation.validate(
///   input,
///   {'email': [DVRule.required, DVRule.email], 'age': [DVRule.min(18)]},
/// );
/// if (result.fails) show(result.errors.first('email'));
/// ```
final class DVValidation {
  /// The one instance, `DV.Validation`.
  const DVValidation();

  /// Runs [rules] over [data] and reports every refusal. See [dvValidate].
  Future<DVValidationResult> validate(
    Map<String, Object?> data,
    Map<String, List<DVRule>> rules, {
    Map<String, String> messages = const <String, String>{},
    Map<String, String> attributes = const <String, String>{},
    String? locale,
  }) =>
      dvValidate(
        data,
        rules,
        messages: messages,
        attributes: attributes,
        locale: locale,
      );

  /// Like [validate], and returns the validated data, or throws a
  /// [DVValidationFailed] that a generated route answers as a 422.
  Future<Map<String, Object?>> check(
    Map<String, Object?> data,
    Map<String, List<DVRule>> rules, {
    Map<String, String> messages = const <String, String>{},
    Map<String, String> attributes = const <String, String>{},
    String? locale,
  }) async {
    final DVValidationResult result = await validate(
      data,
      rules,
      messages: messages,
      attributes: attributes,
      locale: locale,
    );
    result.throwIfFailed();
    return result.validated;
  }

  /// Registers [rule] under [name], so an annotation can reach it with
  /// `DVRule.named(name)`.
  void extend(String name, DVRule rule) => _named[name] = rule;

  /// Forgets the rule registered as [name].
  void forget(String name) => _named.remove(name);

  /// Adds the messages of a language: `DV.Validation.addMessages('fr', {...})`.
  void addMessages(String locale, Map<String, String> templates) =>
      DVValidationMessages.add(locale, templates);
}
