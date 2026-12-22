import 'dart:io';
import 'package:path/path.dart' as p;
import 'backend_parameter_types.dart' show dvDecodedClassName;

class RouteUtils {
  static String routeFor(String rel, String pagesDir) {
    var path =
        rel.replaceFirst(RegExp('^$pagesDir/?'), '').replaceAll('\\', '/');
    path = path
        .replaceFirst(RegExp(r'\.page\.dart$'), '')
        .replaceFirst(RegExp(r'\.dart$'), '');

    // Validation
    if (path.contains('[') && !path.contains(']')) {
      throw FormatException('Unclosed parameter bracket in path: $rel');
    }
    if (path.contains(']') && !path.contains('[')) {
      throw FormatException('Unopened parameter bracket in path: $rel');
    }

    // index at root → '/'
    if (path == 'index') return '/';
    // strip group folders
    path = path.replaceAllMapped(RegExp(r'\(([^)]+)\)/'), (m) => '');
    // A group adds nothing to a path, so an index inside one at the root is
    // the root index too -- checked again now the groups are gone.
    if (path == 'index') return '/';
    // dynamic and catch-all segments
    path = path.replaceAllMapped(RegExp(r'\[([^\]]+)\]'), (m) {
      final seg = m.group(1)!;
      if (seg.contains('...') && !seg.startsWith('...')) {
        throw FormatException(
            'Malformed catch-all parameter (ellipsis must be at start): $rel');
      }
      if (seg.startsWith('...')) return '*${seg.substring(3)}';
      return ':$seg';
    });
    // support nested index: foo/index → /foo
    path = path.replaceFirst(RegExp(r'/index$'), '');
    if (path.isEmpty) return '/';
    return '/$path';
  }

  static String patternToRegex(String pattern) {
    final esc = pattern.replaceAllMapped(
        RegExp(r'([.+*?^${}()\[\]|\\])'), (m) => '\\${m[1]}');
    final named = esc.replaceAllMapped(
        RegExp(r':([a-zA-Z0-9_]+)'), (m) => '(?<${m[1]!}>[^/]+)');
    return '^$named\$';
  }

  static Map<String, String> parseEnvFile(String path, String root) {
    final file = File(p.join(root, path));
    final out = <String, String>{};
    if (!file.existsSync()) return out;
    final lines = file.readAsLinesSync();
    for (var line in lines) {
      line = line.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      var val = line.substring(eq + 1).trim();
      // strip quotes
      if ((val.startsWith('"') && val.endsWith('"')) ||
          (val.startsWith("'") && val.endsWith("'"))) {
        val = val.substring(1, val.length - 1);
      }
      out[key] = val;
    }
    return out;
  }

  static String routeFromRel(String rel, String backendDir) {
    // rel like lib/backend/functions/blog/[id].get.dart
    // Separators are normalised first, and both sides of the comparison are.
    // A route is a URL, not a filesystem path, so the host separator must not
    // reach it — and stripping the prefix before normalising cannot work when
    // `rel` uses backslashes and `backendDir` does not.
    //
    // This used to replaceAll('\\', '/'), which in Dart is the two-character
    // string `\` `\` and so only matched *doubled* backslashes. Windows paths
    // have single ones, so nothing was replaced: the route became
    // `\lib\backend\functions\user\:id`, the prefix strip missed, and the
    // result was written into a Dart literal where `\u` is an invalid escape.
    final normalisedRel = rel.replaceAll(r'\', '/');
    final normalisedBackendDir = backendDir.replaceAll(r'\', '/');
    var path = normalisedRel.replaceFirst(
      RegExp('^$normalisedBackendDir/functions/?'),
      '',
    );
    // strip group folders (parentheses)
    path = path.replaceAllMapped(RegExp(r'\(([^)]+)\)/'), (_) => '');
    // strip extension .dart and method suffix
    if (path.endsWith('.dart')) path = path.substring(0, path.length - 5);
    // split last segment by '.' to separate name and method
    final lastSlash = path.lastIndexOf('/');
    final dir = lastSlash == -1 ? '' : path.substring(0, lastSlash);
    final base = lastSlash == -1 ? path : path.substring(lastSlash + 1);
    final dot = base.lastIndexOf('.');
    final name = dot == -1 ? base : base.substring(0, dot);

    final dirConv =
        dir.split('/').where((s) => s.isNotEmpty).map(segConv).join('/');
    final nameConv = (name == 'index') ? '' : segConv(name);
    final combined = [dirConv, nameConv].where((s) => s.isNotEmpty).join('/');
    return combined.isEmpty ? '' : '/$combined';
  }

  static String segConv(String s) {
    return s.replaceAllMapped(RegExp(r'\[(\.\.\.)?([^\]]+)\]'),
        (m) => m[1] == '...' ? '<${m[2] ?? ''}|.*>' : '<${m[2] ?? ''}>');
  }

  static String toColonPath(String pth) {
    return pth
        .replaceAllMapped(
            RegExp(r'<([^>|]+)\|\. *>').pattern == ''
                ? RegExp('')
                : RegExp(r'<([^>|]+)\|\. *>'),
            (m) => ':${m.group(1)!}')
        .replaceAllMapped(RegExp(r'<([^>]+)>'), (m) => ':${m.group(1)!}');
  }

  static String toUpperCamel(String s) {
    final parts = s.split(RegExp(r'[_]+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    return parts
        .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase())
        .join();
  }

  static String funcNameForFromUrl(String method, String urlPath) {
    var pth = urlPath.replaceAll(RegExp(r'^/+'), '');
    pth = pth.replaceAllMapped(
        RegExp(r'<([^>|]+)\|\.*>'), (m) => 'by_${m.group(1)!}');
    pth =
        pth.replaceAllMapped(RegExp(r'<([^>]+)>'), (m) => 'by_${m.group(1)!}');
    pth = pth.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
    pth = pth.replaceAll(RegExp(r'_+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
    final base = pth.isEmpty ? 'root' : pth;
    return '${method.toLowerCase()}${toUpperCamel(base)}';
  }

  static String paramsListFor(String colonPath) {
    final names = RegExp(r':([a-zA-Z0-9_]+)')
        .allMatches(colonPath)
        .map((m) => m.group(1)!)
        .toList();
    if (names.isEmpty) return '';
    return names.map((n) => 'required String $n').join(', ');
  }

  /// A default value written in a parameter list, when it is one the generated
  /// router can repeat without importing the application: a number, a bool,
  /// `null`, or a text without interpolation. Anything else (a constant, an
  /// enum member) stays the function's own, which it cannot be asked for from
  /// here.
  static String? literalDefault(String? source) {
    if (source == null) return null;
    final String text = source.trim();
    if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text) || text == 'true' || text == 'false' || text == 'null') {
      return text;
    }
    if (RegExp(r"^'[^'\\$]*'$").hasMatch(text) || RegExp(r'^"[^"\\$]*"$').hasMatch(text)) {
      return text;
    }
    return null;
  }

  /// Source that reads parameter [name] as it arrived in the request.
  static String requestValue(String name) =>
      "(req.params['$name'] ?? req.url.queryParameters['$name'] ?? ((body is Map) ? (body['$name']) : null))";

  /// A list parameter as the check reads it: a list stays one, and the text a
  /// query string carries (`1,2,3`, or the `/` form) is split the way [coerce]
  /// splits it, so every element can be checked.
  static String listValue(String name) =>
      '((){ final v = ${requestValue(name)}; if (v is String) { if (v.isEmpty) return <Object?>[]; '
      'return v.contains("/") ? v.split("/") : v.split(","); } return v; }())';

  /// The element types of a list parameter that is read element by element, by
  /// the rule each element has to satisfy. Null for any other type.
  static String? listElementRule(String type) {
    final RegExpMatch? match = RegExp(r'^List<(int|double|num|bool|DateTime)>\??$').firstMatch(type.trim());
    if (match == null) return null;
    return switch (match.group(1)) {
      'int' => 'core.DVRule.integer',
      'bool' => 'core.DVRule.flag',
      'DateTime' => 'core.DVRule.date',
      _ => 'core.DVRule.numeric',
    };
  }

  static String coerce(String name, String type,
      {Iterable<String> declaredModels = const <String>[],
      Map<String, String> classAliases = const <String, String>{},
      bool optional = false,
      String? defaultSource}) {
    final src = requestValue(name);
    final t = type.replaceAll('?', '').trim();
    final bool nullable = type.trim().endsWith('?');
    // What a parameter the request left out (or left blank, for a number, a
    // bool or a date) becomes: the default the function wrote when that is a
    // literal, null when the type allows it. Anything else is a required
    // parameter, which the check ahead of the call already refused.
    String fallback(String zero) {
      if (!optional) return zero;
      return literalDefault(defaultSource) ?? (nullable ? 'null' : zero);
    }

    const String blank = 'v == null || (v is String && v.trim().isEmpty)';
    if (t == 'String' || t.isEmpty || t == 'dynamic') {
      if (t == 'String' && optional) {
        return '((){ final v = $src; if (v == null) return ${fallback('""')}; return v.toString(); }())';
      }
      return '(($src)?.toString() ?? "")';
    }
    if (t == 'int') {
      return '((){ final v = $src; if ($blank) return ${fallback('0')}; if (v is int) return v; '
          'return int.tryParse(v.toString().trim()) ?? ${fallback('0')}; }())';
    }
    if (t == 'double' || t == 'num') {
      final String zero = t == 'double' ? '0.0' : '0';
      final String number = t == 'double' ? 'v.toDouble()' : 'v';
      final String parse = t == 'double' ? 'double.tryParse' : 'num.tryParse';
      return '((){ final v = $src; if ($blank) return ${fallback(zero)}; if (v is num) return $number; '
          'return $parse(v.toString().trim()) ?? ${fallback(zero)}; }())';
    }
    if (t == 'bool') {
      return '((){ final v = $src; if ($blank) return ${fallback('false')}; if (v is bool) return v; '
          'final s = v.toString().trim().toLowerCase(); return s == "true" || s == "1" || s == "yes" || s == "on"; }())';
    }
    if (t == 'DateTime') {
      return '((){ final v = $src; if ($blank) return ${fallback('DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)')}; '
          'if (v is DateTime) return v; return DateTime.tryParse(v.toString().trim()) ?? '
          '${fallback('DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)')}; }())';
    }
    final String? elementRule = listElementRule(type);
    if (elementRule != null) {
      final String element = t.substring(5, t.length - 1);
      final String parse = switch (element) {
        'int' => 'e is int ? e : (int.tryParse(e.toString().trim()) ?? 0)',
        'double' => 'e is num ? e.toDouble() : (double.tryParse(e.toString().trim()) ?? 0.0)',
        'num' => 'e is num ? e : (num.tryParse(e.toString().trim()) ?? 0)',
        'bool' => 'e is bool ? e : (const <String>{"true", "1", "yes", "on"}.contains(e.toString().trim().toLowerCase()))',
        _ => 'e is DateTime ? e : (DateTime.tryParse(e.toString().trim()) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))',
      };
      return '((){ final v = ${listValue(name)}; if (v == null) return ${nullable ? 'null' : '<$element>[]'}; '
          'return <$element>[for (final e in (v as List)) $parse]; }())';
    }
    if (t.startsWith('List<String>')) {
      return '((){ final v = $src; if (v is List) return v.map((e)=>e.toString()).toList(); final s = (v)?.toString() ?? ""; if (s.isEmpty) return <String>[]; return s.contains("/") ? s.split("/") : s.split(","); }())';
    }
    if (declaredModels.contains(t)) {
      final isNullable = type.contains('?');
      if (isNullable) {
        return '((){ final m = ((body is Map) ? (body["$name"] is Map ? Map<String, Object?>.from(body["$name"] as Map) : Map<String, Object?>.from(body)) : null); return m == null ? null : ${t}Parser.fromJson(m); }())';
      }
      return '((){ final m = ((body is Map) ? (body["$name"] is Map ? Map<String, Object?>.from(body["$name"] as Map) : Map<String, Object?>.from(body)) : null); return ${t}Parser.fromJson(m ?? const <String, Object?>{}); }())';
    }
    if (t.startsWith('List<') && t.endsWith('>')) {
      final inner = t.substring(5, t.length - 1).replaceAll('?', '').trim();
      if (declaredModels.contains(inner)) {
        return '((body is Map && body["$name"] is List) ? (body["$name"] as List) : (body is List ? body : const [])).map((e) => ${inner}Parser.fromJson(Map<String, Object?>.from(e as Map))).toList()';
      }
    }
    final String? className = dvDecodedClassName(type);
    if (className != null && classAliases.containsKey(className)) {
      final String alias = classAliases[className]!;
      final bool isNullable = type.trim().endsWith('?');
      final String refusal = "const core.DVRefusal('\"$name\" is missing or is not a valid $className', status: 400)";
      // A query string carries the object as JSON text.
      const String objectOf =
          'if (json is String) { try { json = conv.jsonDecode(json); } catch (_) {} }';
      final String whenNull = isNullable ? 'return null;' : 'throw $refusal;';
      if (type.trim().startsWith('List<')) {
        return '((){ Object? json = $src; $objectOf if (json == null) { $whenNull } if (json is! List) throw $refusal; return json.map((e) { if (e is! Map) throw $refusal; return $alias.$className.fromJson(Map<String, dynamic>.from(e)); }).toList(); }())';
      }
      return '((){ Object? json = $src; $objectOf if (json == null) { $whenNull } if (json is! Map) throw $refusal; return $alias.$className.fromJson(Map<String, dynamic>.from(json)); }())';
    }
    if (t.endsWith('Request') || t.endsWith('RequestType')) return 'req';
    return src; // fallback
  }

  /// Whether a backend function parameter of [type] is supplied by the
  /// server rather than by the caller: the request itself (what [coerce]
  /// answers with `req`) or a [DVContext]. The generated client must not ask
  /// for one, and must not send one.
  static bool injectedByServer(String type) {
    final String bare = type.replaceAll('?', '').trim();
    return bare.endsWith('Request') ||
        bare.endsWith('RequestType') ||
        bare == 'DVContext' ||
        bare.endsWith('.DVContext');
  }

  /// [list] split at the commas that are not inside `<...>`, `(...)` or a
  /// quoted string, so `Map<String, Object?>` and `(int, int)` stay whole.
  static List<String> splitTopLevel(String list) {
    final List<String> parts = <String>[];
    final StringBuffer current = StringBuffer();
    int depth = 0;
    String? quote;
    for (int i = 0; i < list.length; i++) {
      final String c = list[i];
      if (quote != null) {
        current.write(c);
        if (c == r'\' && i + 1 < list.length) {
          current.write(list[++i]);
        } else if (c == quote) {
          quote = null;
        }
        continue;
      }
      if (c == "'" || c == '"') {
        quote = c;
      } else if (c == '<' || c == '(') {
        depth++;
      } else if ((c == '>' && !(i > 0 && list[i - 1] == '=')) || c == ')') {
        if (depth > 0) depth--;
      } else if (c == ',' && depth == 0) {
        parts.add(current.toString());
        current.clear();
        continue;
      }
      current.write(c);
    }
    if (current.isNotEmpty) parts.add(current.toString());
    return parts;
  }

  /// Each parameter of [rawFull] as [onParam] (name, type). [onDetail] is told,
  /// just before, whether the caller may leave it out -- its type is nullable
  /// or it has a default -- and the default's source when it has one.
  static void extractParams(String rawFull, Function(String, String) onParam,
      {Function(String)? onNamed,
      void Function(String name, bool optional, String? defaultSource)? onDetail}) {
    // Comments first: a `// note` beside a parameter otherwise becomes part
    // of the next parameter's type once the list is split on commas.
    final String uncommented = stripComments(rawFull);
    if (uncommented.contains('{') && onNamed != null) onNamed('1');
    final raw = uncommented.replaceAll(RegExp(r'[\{\}\[\]]'), '');
    final parts = splitTopLevel(raw).map((s) => s.trim()).where((s) => s.isNotEmpty);

    for (final pstr0 in parts) {
      var pstr = pstr0.replaceAll(RegExp(r'^required\s+'), '');
      // strip default value
      final eq = pstr.indexOf('=');
      String? defaultSource;
      if (eq != -1) {
        defaultSource = pstr.substring(eq + 1).trim();
        pstr = pstr.substring(0, eq).trim();
      }
      final toks =
          pstr.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      if (toks.isEmpty) continue;
      final nameTok = toks.last.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
      final typeTok = (toks.length > 1
              ? toks.sublist(0, toks.length - 1).join(' ')
              : 'dynamic')
          .trim();
      if (nameTok.isEmpty) continue;
      onDetail?.call(nameTok, defaultSource != null || typeTok.endsWith('?'), defaultSource);
      onParam(nameTok, typeTok);
    }
  }
  /// [source] without its `//` and `/* */` comments. Quoted strings are kept
  /// whole, so a default value such as 'https://example.com' survives.
  static String stripComments(String source) {
    final StringBuffer out = StringBuffer();
    int i = 0;
    String? quote;
    while (i < source.length) {
      final String c = source[i];
      if (quote != null) {
        out.write(c);
        if (c == r'\' && i + 1 < source.length) {
          out.write(source[i + 1]);
          i += 2;
          continue;
        }
        if (c == quote) quote = null;
        i++;
        continue;
      }
      if (c == "'" || c == '"') {
        quote = c;
        out.write(c);
        i++;
        continue;
      }
      if (source.startsWith('//', i)) {
        final int end = source.indexOf('\n', i);
        i = end == -1 ? source.length : end;
        continue;
      }
      if (source.startsWith('/*', i)) {
        final int end = source.indexOf('*/', i + 2);
        i = end == -1 ? source.length : end + 2;
        out.write(' ');
        continue;
      }
      out.write(c);
      i++;
    }
    return out.toString();
  }
}
