/// The per-field messages a validation produced.
library;

/// What validation refused, by field: every message a field earned, in the
/// order its rules ran.
///
/// A nested or list field is named by its path (`items.1.sku`, `address.zip`),
/// the same path the rule was declared on, so a form can find the input a
/// message belongs to. Immutable; the same shape travels in a 422 body as
/// `{"errors": {"field": ["message", ...]}}` and is read back by
/// [DVErrorBag.fromJson] on the client.
final class DVErrorBag {
  /// A bag of [messages], by field. Fields with no message are dropped.
  DVErrorBag(Map<String, List<String>> messages)
      : _messages = Map<String, List<String>>.unmodifiable(<String, List<String>>{
          for (final MapEntry<String, List<String>> entry in messages.entries)
            if (entry.value.isNotEmpty)
              entry.key: List<String>.unmodifiable(entry.value),
        });

  /// A bag with nothing in it.
  static final DVErrorBag empty = DVErrorBag(const <String, List<String>>{});

  /// Reads the `errors` object of a 422 body. Anything that is not a map of
  /// lists of text is ignored, so a hostile or older server cannot make the
  /// client throw while it reports a failure.
  factory DVErrorBag.fromJson(Object? json) {
    if (json is! Map) return empty;
    final Map<String, List<String>> messages = <String, List<String>>{};
    for (final MapEntry<Object?, Object?> entry in json.entries) {
      final Object? value = entry.value;
      if (entry.key is! String) continue;
      if (value is List) {
        messages[entry.key! as String] = <String>[
          for (final Object? text in value)
            if (text is String) text,
        ];
      } else if (value is String) {
        messages[entry.key! as String] = <String>[value];
      }
    }
    return DVErrorBag(messages);
  }

  final Map<String, List<String>> _messages;

  /// Whether nothing was refused.
  bool get isEmpty => _messages.isEmpty;

  /// Whether something was refused.
  bool get isNotEmpty => _messages.isNotEmpty;

  /// The fields with a message, in the order they were first refused.
  List<String> get fields => _messages.keys.toList(growable: false);

  /// How many messages there are, across every field.
  int get count =>
      _messages.values.fold<int>(0, (int total, List<String> list) => total + list.length);

  /// Every message, field by field.
  List<String> get all => <String>[
        for (final List<String> list in _messages.values) ...list,
      ];

  /// Whether [field] was refused.
  bool has(String field) => _messages.containsKey(field);

  /// Every message [field] earned; empty when it was not refused.
  List<String> get(String field) => _messages[field] ?? const <String>[];

  /// The first message [field] earned, or null.
  String? first(String field) => get(field).isEmpty ? null : get(field).first;

  /// Whether any field at or under [path] was refused: `hasUnder('items')` is
  /// true for `items.1.sku`.
  bool hasUnder(String path) =>
      _messages.keys.any((String key) => key == path || key.startsWith('$path.'));

  /// The bag as the JSON a 422 body carries.
  Map<String, Object?> toJson() => <String, Object?>{
        for (final MapEntry<String, List<String>> entry in _messages.entries)
          entry.key: entry.value,
      };

  @override
  String toString() => 'DVErrorBag(${toJson()})';
}
