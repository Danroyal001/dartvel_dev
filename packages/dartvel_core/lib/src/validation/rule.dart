/// The rules a value is checked against.
library;

import 'dart:async';
import 'dart:convert';

import 'validator.dart';

/// Why a rule refused a value.
///
/// [key] picks the message (`min`, `required`) and [type] narrows it where a
/// rule reads the value as a number, a text or a list. [message] is the
/// rule's own wording for a custom rule; a message the application configured
/// for the field or the rule wins over it.
final class DVRuleFailure {
  /// A refusal under [key].
  const DVRuleFailure(
    this.key, {
    this.type,
    this.message,
    this.parameters = const <String, Object?>{},
  });

  /// The message key, such as `min` or `unique`.
  final String key;

  /// `numeric`, `string` or `list` for a rule that measures; otherwise null.
  final String? type;

  /// A message template of the rule's own, used when nothing configured says
  /// otherwise. `{attribute}` and the [parameters] are filled in.
  final String? message;

  /// What the message may name: `min`, `max`, `other`, `values`.
  final Map<String, Object?> parameters;
}

/// What a rule can see while it checks one value.
final class DVRuleContext {
  /// For the validator, and for a test of a custom rule.
  DVRuleContext({
    required this.field,
    required this.value,
    required this.data,
    this.pattern,
    this.numeric = false,
    this.locale,
    this.modelType,
    this.keyField,
  });

  /// The field being checked, as a path: `email`, `items.1.sku`.
  final String field;

  /// The rule set's own path, with `*` where the list index was
  /// (`items.*.sku`). Null when the field was declared by its own name.
  final String? pattern;

  /// The value, or null when the key is absent.
  final Object? value;

  /// The whole input.
  final Map<String, Object?> data;

  /// Whether the field's rules say it is a number (`numeric` or `integer`), so
  /// that `min`, `max`, `between` and `size` read the text `'7'` as 7 rather
  /// than as one character long.
  final bool numeric;

  /// The language messages are told in.
  final String? locale;

  /// The model whose record is being validated, when one is; `unique` leaves
  /// the record being edited out of its search.
  final Type? modelType;

  /// The name of that model's key field.
  final String? keyField;

  /// The value at [path], absolute or a sibling of this field (`start` beside
  /// `items.0.end` means `items.0.start`). Null when absent.
  Object? other(String path) => dvValueAt(data, _resolve(path)).value;

  /// Whether the input has a key at [path], even with a null or empty value.
  bool otherPresent(String path) => dvValueAt(data, _resolve(path)).found;

  /// Whether the input has [path] with something in it.
  bool otherFilled(String path) => !dvIsEmpty(other(path));

  String _resolve(String path) {
    if (dvValueAt(data, path).found) return path;
    final int dot = field.lastIndexOf('.');
    if (dot < 0) return path;
    final String sibling = '${field.substring(0, dot)}.$path';
    return dvValueAt(data, sibling).found ? sibling : path;
  }
}

/// One condition on a value.
///
/// Built-in rules are constants and `const` constructors, so a model field
/// or a backend function can carry them in an annotation:
///
/// ```dart
/// @DVModel.validate(rules: [DVRule.required, DVRule.email, DVRule.max(120)])
/// required final String email,
/// ```
///
/// A rule that needs the database names a model, never a table
/// (`DVRule.unique(User)`). A rule an application writes is a class extending
/// [DVRule] and overriding [check], a closure given to [DVRule.custom], or a
/// name registered once with `DV.Validation.extend` and reached from an
/// annotation as `DVRule.named('phone')`.
///
/// Most rules skip an empty value (null or text of only spaces), so an
/// optional field with a format rule can be left blank; [required] and the
/// rules about presence run regardless.
class DVRule {
  /// A rule of [key]. For subclasses, which override [check].
  const DVRule(this.key)
      : first = null,
        second = null,
        third = null,
        values = const <Object?>[];

  const DVRule._(
    this.key, {
    this.first,
    this.second,
    this.third,
    this.values = const <Object?>[],
  });

  /// What the rule is called, and the start of its message key.
  final String key;

  /// The arguments a built-in rule was given, in order; a rule with a list of
  /// them (`oneOf`, `startsWith`) keeps it in [values]. A custom rule class
  /// ignores all four.
  final Object? first;

  /// See [first].
  final Object? second;

  /// See [first].
  final Object? third;

  /// See [first].
  final List<Object?> values;

  /// Whether the rule runs on an empty value. Only the rules about presence
  /// do; every other rule leaves an empty value to them.
  bool get implicit => const <String>{
        'required', 'present', 'filled', 'prohibited', 'requiredIf',
        'requiredUnless', 'requiredWith', 'requiredWithAll',
        'requiredWithout', 'accepted', 'declined', 'prohibitedIf', 'given',
      }.contains(key);

  /// Checks one value. Null when it passes. A built-in rule is decided by its
  /// [key] and its arguments; a subclass decides for itself, and may be async
  /// (a lookup in the database, a call out).
  FutureOr<DVRuleFailure?> check(DVRuleContext context) =>
      dvCheckBuiltInRule(this, context);

  // ---- presence ------------------------------------------------------------

  /// The value has to be there and not empty: not null, not text of only
  /// spaces, not an empty list or map. `0` and `false` count as there.
  static const DVRule required = DVRule('required');

  /// The key may be there, empty or not. Only skips the other rules when it
  /// is absent; see [sometimes].
  static const DVRule nullable = DVRule('nullable');

  /// Skip every rule on this field when the key is not in the input at all.
  static const DVRule sometimes = DVRule('sometimes');

  /// Stop checking this field at its first refused rule.
  static const DVRule bail = DVRule('bail');

  /// The key has to be in the input, empty or not.
  static const DVRule present = DVRule('present');

  /// When the key is in the input it must not be empty.
  static const DVRule filled = DVRule('filled');

  /// The field must be absent or empty.
  static const DVRule prohibited = DVRule('prohibited');

  /// Required when [field] equals [value].
  const DVRule.requiredIf(String field, Object? value)
      : this._('requiredIf', first: field, second: value);

  /// Required unless [field] equals [value].
  const DVRule.requiredUnless(String field, Object? value)
      : this._('requiredUnless', first: field, second: value);

  /// Required when any of [fields] is filled.
  const DVRule.requiredWith(List<String> fields)
      : this._('requiredWith', values: fields);

  /// Required when all of [fields] are filled.
  const DVRule.requiredWithAll(List<String> fields)
      : this._('requiredWithAll', values: fields);

  /// Required when any of [fields] is empty.
  const DVRule.requiredWithout(List<String> fields)
      : this._('requiredWithout', values: fields);

  /// Must be absent or empty when [field] equals [value].
  const DVRule.prohibitedIf(String field, Object? value)
      : this._('prohibitedIf', first: field, second: value);

  /// One of `yes`, `on`, `1`, `true` (and the booleans): terms of service.
  static const DVRule accepted = DVRule('accepted');

  /// One of `no`, `off`, `0`, `false`.
  static const DVRule declined = DVRule('declined');

  // ---- types ---------------------------------------------------------------

  /// Text.
  static const DVRule string = DVRule('string');

  /// Text, or a number or bool the server reads as text: what a `String`
  /// parameter implies. A list or an object is refused rather than printed.
  static const DVRule text = DVRule('text');

  /// A bool as the server reads one: `true`, `false`, `1`, `0`, `yes`, `no`,
  /// `on`, `off` (any case), or a real bool. What a `bool` parameter implies.
  static const DVRule flag = DVRule('flag');

  /// The value is not null. Unlike [required] an empty text passes, which is
  /// what a `String` parameter implies: `?q=` is a search for nothing, and a
  /// request that left `q` out altogether is not.
  static const DVRule given = DVRule('given');

  /// A whole number, or text that is one.
  static const DVRule integer = DVRule('integer');

  /// A number, or text that is one.
  static const DVRule numeric = DVRule('numeric');

  /// `true`, `false`, `1`, `0`, or those as text.
  static const DVRule boolean = DVRule('boolean');

  /// A list.
  static const DVRule list = DVRule('list');

  /// A date: a [DateTime], or text `DateTime.parse` reads.
  static const DVRule date = DVRule('date');

  /// A date before [dateOrField]: a date such as `2030-01-01`, `today`,
  /// `now`, `tomorrow`, `yesterday`, or the name of another field.
  const DVRule.before(String dateOrField) : this._('before', first: dateOrField);

  /// A date on or before [dateOrField].
  const DVRule.beforeOrEqual(String dateOrField)
      : this._('beforeOrEqual', first: dateOrField);

  /// A date after [dateOrField].
  const DVRule.after(String dateOrField) : this._('after', first: dateOrField);

  /// A date on or after [dateOrField].
  const DVRule.afterOrEqual(String dateOrField)
      : this._('afterOrEqual', first: dateOrField);

  // ---- size ----------------------------------------------------------------

  /// At least [value]: a number's size, a text's length, a list's count.
  const DVRule.min(num value) : this._('min', first: value);

  /// At most [value].
  const DVRule.max(num value) : this._('max', first: value);

  /// From [low] to [high], both included.
  const DVRule.between(num low, num high) : this._('between', first: low, second: high);

  /// Exactly [value].
  const DVRule.size(num value) : this._('size', first: value);

  /// Text of exactly [count] digits.
  const DVRule.digits(int count) : this._('digits', first: count);

  /// Text of [low] to [high] digits.
  const DVRule.digitsBetween(int low, int high)
      : this._('digitsBetween', first: low, second: high);

  /// A number that divides evenly by [value].
  const DVRule.multipleOf(num value) : this._('multipleOf', first: value);

  // ---- text ----------------------------------------------------------------

  /// An email address.
  static const DVRule email = DVRule('email');

  /// An absolute URL with a host.
  static const DVRule url = DVRule('url');

  /// A UUID.
  static const DVRule uuid = DVRule('uuid');

  /// An IPv4 or IPv6 address.
  static const DVRule ip = DVRule('ip');

  /// An IPv4 address.
  static const DVRule ipv4 = DVRule('ipv4');

  /// An IPv6 address.
  static const DVRule ipv6 = DVRule('ipv6');

  /// Text that parses as JSON.
  static const DVRule json = DVRule('json');

  /// Text the whole of which matches [pattern], as `@DVModel.validate(pattern:)`
  /// does. Anchors are not needed.
  const DVRule.regex(String pattern) : this._('regex', first: pattern);

  /// Text that does not match [pattern] anywhere.
  const DVRule.notRegex(String pattern) : this._('notRegex', first: pattern);

  /// Letters only.
  static const DVRule alpha = DVRule('alpha');

  /// Letters and digits.
  static const DVRule alphaNum = DVRule('alphaNum');

  /// Letters, digits, dashes and underscores.
  static const DVRule alphaDash = DVRule('alphaDash');

  /// No uppercase letter.
  static const DVRule lowercase = DVRule('lowercase');

  /// No lowercase letter.
  static const DVRule uppercase = DVRule('uppercase');

  /// Starts with one of [prefixes].
  const DVRule.startsWith(List<String> prefixes) : this._('startsWith', values: prefixes);

  /// Ends with one of [suffixes].
  const DVRule.endsWith(List<String> suffixes) : this._('endsWith', values: suffixes);

  // ---- sets and fields -----------------------------------------------------

  /// One of [values] (Laravel's `in`).
  const DVRule.oneOf(List<Object> values) : this._('oneOf', values: values);

  /// None of [values] (Laravel's `not_in`).
  const DVRule.noneOf(List<Object> values) : this._('noneOf', values: values);

  /// A list with no repeated value.
  static const DVRule distinct = DVRule('distinct');

  /// Another field, `<field>_confirmation` or `<field>Confirmation`, holds the
  /// same value: a password typed twice.
  static const DVRule confirmed = DVRule('confirmed');

  /// Equal to [field].
  const DVRule.same(String field) : this._('same', first: field);

  /// Not equal to [field].
  const DVRule.different(String field) : this._('different', first: field);

  // ---- the database --------------------------------------------------------

  /// No record of [model] already holds this value.
  ///
  /// Looks in [field] (this field's own name when omitted). On a model's own
  /// rules the record being saved is left out; on a backend function's, name
  /// the input that carries the record's key as [ignoreField] to leave an edit
  /// of that record out. The model names a [DVModelProbe], which every
  /// generated model registers.
  const DVRule.unique(Type model, {String? field, String? ignoreField})
      : this._('unique', first: model, second: field, third: ignoreField);

  /// A record of [model] holds this value in [field] (this field's own name
  /// when omitted).
  const DVRule.exists(Type model, {String? field})
      : this._('exists', first: model, second: field);

  // ---- structure -----------------------------------------------------------

  /// Applies [rules] to every element of a list: `tags.0`, `tags.1`.
  const DVRule.each(List<DVRule> rules) : this._('each', values: rules);

  /// Applies rules to the keys of a map, as `address.zip` does with a dotted
  /// name.
  const DVRule.nested(Map<String, List<DVRule>> rules)
      : this._('nested', first: rules);

  /// Adds [rules] to the field only while [condition] holds. Not constant:
  /// for a rule set built in code. `DV.Validation.validate` evaluates it
  /// with the field's value and the whole input.
  factory DVRule.when(
    bool Function(DVRuleContext context) condition,
    List<DVRule> rules,
  ) = _ConditionalRule;

  /// Adds [rules] to the field only while [condition] does not hold.
  factory DVRule.unless(
    bool Function(DVRuleContext context) condition,
    List<DVRule> rules,
  ) =>
      _ConditionalRule((DVRuleContext context) => !condition(context), rules);

  /// A rule written as a closure. Returns null when the value is fine, or the
  /// message to show (a template; `{attribute}` is filled in). May be async.
  factory DVRule.custom(
    FutureOr<String?> Function(Object? value, DVRuleContext context) check,
  ) = _ClosureRule;

  /// A rule registered once with `DV.Validation.extend(name, rule)`. This is
  /// how an annotation reaches a rule it cannot construct: annotations take
  /// only constants. A name nobody registered is a [StateError] when the rule
  /// runs, never a silent pass.
  const DVRule.named(String name) : this._('named', first: name);

  @override
  String toString() => values.isEmpty && first == null ? 'DVRule.$key' : 'DVRule.$key(${<Object?>[first, second, third, ...values].where((Object? v) => v != null).join(", ")})';
}

class _ConditionalRule extends DVRule {
  _ConditionalRule(this.condition, this.rules) : super('when');

  final bool Function(DVRuleContext context) condition;
  final List<DVRule> rules;

  @override
  bool get implicit => true;

  @override
  FutureOr<DVRuleFailure?> check(DVRuleContext context) => null;
}

class _ClosureRule extends DVRule {
  _ClosureRule(this.closure) : super('custom');

  final FutureOr<String?> Function(Object? value, DVRuleContext context) closure;

  @override
  Future<DVRuleFailure?> check(DVRuleContext context) async {
    final String? message = await closure(context.value, context);
    return message == null ? null : DVRuleFailure('custom', message: message);
  }
}

/// The condition of a [DVRule.when] / [DVRule.unless], and the rules it adds.
/// For the validator.
({bool Function(DVRuleContext) condition, List<DVRule> rules})? dvConditionOf(DVRule rule) =>
    rule is _ConditionalRule ? (condition: rule.condition, rules: rule.rules) : null;

// ---- helpers shared with the validator ---------------------------------------

/// Whether [value] counts as empty: null, text of only spaces, an empty list
/// or map. Zero and `false` are values.
bool dvIsEmpty(Object? value) =>
    value == null ||
    (value is String && value.trim().isEmpty) ||
    (value is Iterable && value.isEmpty) ||
    (value is Map && value.isEmpty);

/// The value at dotted [path] in [data], and whether the path is there at
/// all. A list is entered by index.
({bool found, Object? value}) dvValueAt(Object? data, String path) {
  Object? current = data;
  for (final String segment in path.split('.')) {
    if (current is Map) {
      if (!current.containsKey(segment)) return (found: false, value: null);
      current = current[segment];
    } else if (current is List) {
      final int? index = int.tryParse(segment);
      if (index == null || index < 0 || index >= current.length) {
        return (found: false, value: null);
      }
      current = current[index];
    } else {
      return (found: false, value: null);
    }
  }
  return (found: true, value: current);
}

num? _asNumber(Object? value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value.trim());
  return null;
}

DateTime? _asDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value.trim());
  return null;
}

DateTime? _dateOrField(String reference, DVRuleContext context) {
  final ({bool found, Object? value}) fromField = dvValueAt(context.data, reference);
  if (fromField.found) return _asDate(fromField.value);
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  return switch (reference) {
    'now' => now,
    'today' => today,
    'tomorrow' => today.add(const Duration(days: 1)),
    'yesterday' => today.subtract(const Duration(days: 1)),
    _ => DateTime.tryParse(reference),
  };
}

/// How big [value] is for `min`, `max`, `between` and `size`, and which
/// message it earns.
({num size, String type})? _measure(Object? value, DVRuleContext context) {
  if (value is num) return (size: value, type: 'numeric');
  if (value is List || value is Map) {
    return (size: (value as dynamic).length as int, type: 'list');
  }
  if (value is String) {
    if (context.numeric) {
      final num? number = _asNumber(value);
      if (number != null) return (size: number, type: 'numeric');
    }
    return (size: value.runes.length, type: 'string');
  }
  return null;
}

String _text(num value) =>
    value == value.roundToDouble() ? '${value.toInt()}' : '$value';

/// A letter or digit in any script, so `élise@bücher.de` is an address.
const String _emailChar = r'\p{L}\p{N}';

final RegExp _emailPattern = RegExp(
  "^[$_emailChar.!#\$%&'*+/=?^_`{|}~-]+"
  '@[$_emailChar](?:[$_emailChar-]{0,61}[$_emailChar])?'
  '(?:\\.[$_emailChar](?:[$_emailChar-]{0,61}[$_emailChar])?)+\$',
  unicode: true,
);

/// Whether [text] is an e-mail address: the one answer `DVRule.email`, the
/// sign-up and address-change endpoints and `dartvel.infra` all give.
///
/// A local part of letters and digits in any script and the characters RFC
/// 5322 allows unquoted, at most 64 long; a domain of at least two labels,
/// each of letters, digits and inner hyphens; at most 254 in all. A
/// quoted local part and an address literal (`a@[192.0.2.1]`) are refused:
/// no mailbox a person types needs them, and they are how a "valid" address
/// smuggles spaces and brackets into a header.
bool dvIsEmailAddress(String text) {
  final int at = text.indexOf('@');
  return text.length <= 254 &&
      at > 0 &&
      at <= 64 &&
      _emailPattern.hasMatch(text);
}
final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// The longest text a pattern is run against, so a hostile value cannot make
/// a backtracking expression run for long.
const int dvPatternInputLimit = 10000;

bool _isIpv4(String text) {
  try {
    Uri.parseIPv4Address(text);
    return !text.split('.').any((String part) => part.length > 1 && part.startsWith('0'));
  } on FormatException {
    return false;
  }
}

bool _isIpv6(String text) {
  try {
    Uri.parseIPv6Address(text);
    return true;
  } on FormatException {
    return false;
  }
}

bool _same(Object? a, Object? b) => a == b || (a != null && b != null && '$a' == '$b');

/// Decides a built-in [rule] by its key. The one place the rule vocabulary is
/// implemented; [DVRule.check] calls it.
FutureOr<DVRuleFailure?> dvCheckBuiltInRule(DVRule rule, DVRuleContext context) {
  final Object? value = context.value;
  final Object? a = rule.first;
  final Object? b = rule.second;
  final List<Object?> args = rule.values;
  DVRuleFailure refuse([Map<String, Object?> parameters = const <String, Object?>{}, String? type]) =>
      DVRuleFailure(rule.key, type: type, parameters: parameters);

  bool anyFilled(Iterable<Object?> names) => names.any((Object? n) => context.otherFilled('$n'));

  switch (rule.key) {
    case 'nullable' || 'sometimes' || 'bail':
      return null;
    case 'required':
      return dvIsEmpty(value) ? refuse() : null;
    case 'present':
      return dvValueAt(context.data, context.field).found ? null : refuse();
    case 'filled':
      final bool found = dvValueAt(context.data, context.field).found;
      return found && dvIsEmpty(value) ? refuse() : null;
    case 'prohibited':
      return dvIsEmpty(value) ? null : refuse();
    case 'prohibitedIf':
      return _same(context.other('${a}'), b) && !dvIsEmpty(value) ? refuse() : null;
    case 'requiredIf':
      return _same(context.other('${a}'), b) && dvIsEmpty(value)
          ? const DVRuleFailure('required')
          : null;
    case 'requiredUnless':
      return !_same(context.other('${a}'), b) && dvIsEmpty(value)
          ? const DVRuleFailure('required')
          : null;
    case 'requiredWith':
      return anyFilled(args) && dvIsEmpty(value) ? const DVRuleFailure('required') : null;
    case 'requiredWithAll':
      return args.every((Object? n) => context.otherFilled('$n')) && dvIsEmpty(value)
          ? const DVRuleFailure('required')
          : null;
    case 'requiredWithout':
      return args.any((Object? n) => !context.otherFilled('$n')) && dvIsEmpty(value)
          ? const DVRuleFailure('required')
          : null;
    case 'accepted':
      return const <String>{'yes', 'on', '1', 'true'}.contains('$value'.toLowerCase())
          ? null
          : refuse();
    case 'declined':
      return const <String>{'no', 'off', '0', 'false'}.contains('$value'.toLowerCase())
          ? null
          : refuse();
    case 'given':
      return value == null ? const DVRuleFailure('required') : null;
    case 'text':
      return value is String || value is num || value is bool ? null : const DVRuleFailure('string');
    case 'flag':
      return value is bool ||
              (value is num && (value == 0 || value == 1)) ||
              const <String>{'true', 'false', '1', '0', 'yes', 'no', 'on', 'off'}
                  .contains('$value'.trim().toLowerCase())
          ? null
          : const DVRuleFailure('boolean');
    case 'string':
      return value is String ? null : refuse();
    case 'integer':
      return value is int || (value is String && RegExp(r'^[+-]?\d+$').hasMatch(value.trim()))
          ? null
          : refuse();
    case 'numeric':
      return _asNumber(value) != null ? null : refuse();
    case 'boolean':
      return value is bool ||
              const <String>{'true', 'false', '1', '0'}.contains('$value'.toLowerCase())
          ? null
          : refuse();
    case 'list':
      return value is List ? null : refuse();
    case 'date':
      return _asDate(value) != null ? null : refuse();
    case 'before' || 'beforeOrEqual' || 'after' || 'afterOrEqual':
      final DateTime? mine = _asDate(value);
      final DateTime? theirs = _dateOrField('${a}', context);
      if (mine == null || theirs == null) return refuse(<String, Object?>{'other': a});
      final int order = mine.compareTo(theirs);
      final bool ok = switch (rule.key) {
        'before' => order < 0,
        'beforeOrEqual' => order <= 0,
        'after' => order > 0,
        _ => order >= 0,
      };
      return ok ? null : refuse(<String, Object?>{'other': a});
    case 'min' || 'max' || 'between' || 'size':
      final ({num size, String type})? measured = _measure(value, context);
      if (measured == null) return null;
      final num size = measured.size;
      final bool ok = switch (rule.key) {
        'min' => size >= (a! as num),
        'max' => size <= (a! as num),
        'between' => size >= (a! as num) && size <= (b! as num),
        _ => size == (a! as num),
      };
      if (ok) return null;
      return refuse(<String, Object?>{
        if (rule.key == 'min') 'min': _text(a as num),
        if (rule.key == 'max') 'max': _text(a as num),
        if (rule.key == 'between') ...<String, Object?>{
          'min': _text(a as num),
          'max': _text(b as num),
        },
        if (rule.key == 'size') 'size': _text(a as num),
      }, measured.type);
    case 'digits':
      final String text = '$value';
      return RegExp(r'^\d+$').hasMatch(text) && text.length == (a! as int)
          ? null
          : refuse(<String, Object?>{'digits': a});
    case 'digitsBetween':
      final String text = '$value';
      return RegExp(r'^\d+$').hasMatch(text) &&
              text.length >= (a! as int) &&
              text.length <= (b! as int)
          ? null
          : refuse(<String, Object?>{'min': a, 'max': b});
    case 'multipleOf':
      final num? number = _asNumber(value);
      final num step = a! as num;
      return number != null && step != 0 && (number % step).abs() < 1e-9
          ? null
          : refuse(<String, Object?>{'value': _text(step)});
    case 'email':
      return value is String && dvIsEmailAddress(value) ? null : refuse();
    case 'url':
      final Uri? uri = value is String ? Uri.tryParse(value.trim()) : null;
      return uri != null && uri.hasScheme && uri.host.isNotEmpty ? null : refuse();
    case 'uuid':
      return value is String && _uuidPattern.hasMatch(value) ? null : refuse();
    case 'ip':
      return value is String && (_isIpv4(value) || _isIpv6(value)) ? null : refuse();
    case 'ipv4':
      return value is String && _isIpv4(value) ? null : refuse();
    case 'ipv6':
      return value is String && _isIpv6(value) ? null : refuse();
    case 'json':
      if (value is! String) return refuse();
      try {
        jsonDecode(value);
        return null;
      } on FormatException {
        return refuse();
      }
    case 'regex' || 'notRegex':
      if (value is! String) return refuse(<String, Object?>{'pattern': a});
      if (value.length > dvPatternInputLimit) {
        return refuse(<String, Object?>{'pattern': a});
      }
      final RegExp expression = RegExp('${a}');
      if (rule.key == 'regex') {
        final RegExpMatch? match = expression.firstMatch(value);
        final bool whole = match != null && match.start == 0 && match.end == value.length;
        return whole ? null : refuse(<String, Object?>{'pattern': a});
      }
      return expression.hasMatch(value) ? refuse(<String, Object?>{'pattern': a}) : null;
    case 'alpha':
      return value is String && RegExp(r'^\p{L}+$', unicode: true).hasMatch(value) ? null : refuse();
    case 'alphaNum':
      return value is String && RegExp(r'^[\p{L}\p{N}]+$', unicode: true).hasMatch(value)
          ? null
          : refuse();
    case 'alphaDash':
      return value is String && RegExp(r'^[\p{L}\p{N}_-]+$', unicode: true).hasMatch(value)
          ? null
          : refuse();
    case 'lowercase':
      return value is String && value == value.toLowerCase() ? null : refuse();
    case 'uppercase':
      return value is String && value == value.toUpperCase() ? null : refuse();
    case 'startsWith':
      return value is String && args.any((Object? p) => value.startsWith('$p')) ? null : refuse(<String, Object?>{'values': args.join(', ')});
    case 'endsWith':
      return value is String && args.any((Object? p) => value.endsWith('$p')) ? null : refuse(<String, Object?>{'values': args.join(', ')});
    case 'oneOf':
      return args.any((Object? option) => _same(option, value))
          ? null
          : refuse(<String, Object?>{'values': args.join(', ')});
    case 'noneOf':
      return args.any((Object? option) => _same(option, value))
          ? refuse(<String, Object?>{'values': args.join(', ')})
          : null;
    case 'distinct':
      if (value is! List) return null;
      final Set<String> seen = <String>{};
      for (final Object? item in value) {
        if (!seen.add('$item')) return refuse();
      }
      return null;
    case 'confirmed':
      final Object? snake = context.other('${_leaf(context.field)}_confirmation');
      final Object? camel = context.other('${_leaf(context.field)}Confirmation');
      final Object? confirmation = snake ?? camel;
      return _same(confirmation, value) ? null : refuse();
    case 'same':
      return _same(context.other('${a}'), value) ? null : refuse(<String, Object?>{'other': a});
    case 'different':
      return _same(context.other('${a}'), value) ? refuse(<String, Object?>{'other': a}) : null;
    case 'unique' || 'exists':
      return _checkDatabase(rule, context);
    case 'named':
      final DVRule? registered = dvNamedRule('${a}');
      if (registered == null) {
        throw StateError(
          'No validation rule is registered as "${a}". Register it once at '
          'start-up with DV.Validation.extend("${a}", rule) before the rule runs.',
        );
      }
      return registered.check(context);
    default:
      throw StateError('Unknown validation rule "${rule.key}".');
  }
}

String _leaf(String path) => path.contains('.') ? path.substring(path.lastIndexOf('.') + 1) : path;

Future<DVRuleFailure?> _checkDatabase(DVRule rule, DVRuleContext context) async {
  final Type model = rule.first! as Type;
  final DVModelProbe? probe = dvModelProbeFor(model);
  if (probe == null) {
    throw StateError(
      'DVRule.${rule.key}($model) needs $model to be a generated data model, and none '
      'is registered. Check the type is the generated public class, and that its '
      'file is part of the build.',
    );
  }
  final String column = (rule.second as String?) ?? _leaf(context.pattern ?? context.field);
  Object? exceptKey;
  if (rule.key == 'unique') {
    final String? ignoreField = rule.third as String?;
    if (ignoreField != null) {
      exceptKey = context.other(ignoreField);
    } else if (context.modelType == model && context.keyField != null) {
      exceptKey = context.other(context.keyField!);
    }
  }
  final bool found = await probe.has(column, context.value, exceptKey: exceptKey);
  if (rule.key == 'unique') return found ? const DVRuleFailure('unique') : null;
  return found ? null : const DVRuleFailure('exists');
}
