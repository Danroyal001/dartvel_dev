import 'dart:convert';

/// Keyed object files imported through a model's generated NDJSON codec.
/// An outer key wins over a conflicting key inside the row. Invalid rows
/// throw rather than being omitted; callers retain the raw artifact as well.
String dvModelMapNdjson(String content, {required String keyField}) {
  final value = jsonDecode(content);
  if (value is! Map<String, dynamic>)
    throw const FormatException('Expected a keyed model object');
  final rows = <String>[];
  for (final entry in value.entries) {
    if (entry.value is! Map)
      throw const FormatException('A keyed model row must be an object');
    rows.add(
      jsonEncode(<String, Object?>{
        ...(entry.value as Map).cast<String, Object?>(),
        keyField: entry.key,
      }),
    );
  }
  return rows.join('\n');
}
