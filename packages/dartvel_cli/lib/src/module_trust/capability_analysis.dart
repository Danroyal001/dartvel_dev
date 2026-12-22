/// The capabilities a module's code uses, read from the code.
///
/// The manifest is not a promise a module makes about itself: publishing
/// derives the list from this and refuses when the declaration disagrees, and
/// mounting checks this against the parent's grant. So what matters is not
/// finding the obvious call, it is not seeing less than the compiler does --
/// a use this misses is a use nobody is ever asked to grant.
///
/// It is a lexical analysis, the same kind the secrets check is: it knows
/// Dart's comments and strings exactly, and it knows the call shapes Dartvel
/// owns. It does not follow values through variables. Where a capability's
/// target is not a literal -- a URL, a secret name or a path built at runtime
/// -- the use is reported as unresolved rather than dropped, because a domain
/// the build cannot see is a domain nobody can grant.
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVBilling, DVBillingProviderName;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../analysis/dart_source_lexer.dart';
import 'capabilities.dart';

export '../analysis/dart_source_lexer.dart'
    show DVDartSourceView, dvDartSourceView;

/// One place in a module's code.
class DVModuleCodeUse {
  const DVModuleCodeUse({
    required this.file,
    required this.line,
    required this.what,
  });

  /// Relative to the module's project, with forward slashes.
  final String file;
  final int line;
  final String what;

  @override
  String toString() => '$file:$line: $what';
}

/// What a module's code reaches past its own boundary with.
class DVModuleCodeAnalysis {
  const DVModuleCodeAnalysis({
    required this.uses,
    this.ownNetwork = const <DVModuleCodeUse>[],
    this.unresolved = const <DVModuleCodeUse>[],
  });

  /// Every capability the code uses whose target is a literal.
  final DVModuleCapabilities uses;

  /// Connections the module opens itself instead of through a generated or
  /// Dartvel-owned call: DV-MODULE-008.
  final List<DVModuleCodeUse> ownNetwork;

  /// Uses whose target the build cannot read.
  final List<DVModuleCodeUse> unresolved;
}

/// The host an absolute URL literal calls, or null when it is not one.
String? _hostOf(String url) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  if (!const <String>['http', 'https', 'ws', 'wss'].contains(uri.scheme)) {
    return null;
  }
  return dvNormaliseEgressDomain(uri.host);
}

final RegExp _bearerSecret = RegExp(r'\bbearerSecret\s*:');
final RegExp _httpCall = RegExp(
  r'(?:\bDV\s*\.\s*Http|\bDVHttp\s*\(\s*\))\s*\.\s*(get|head|delete|post|put|patch|send)\s*\(',
);
final RegExp _baseUrl = RegExp(r'\bbaseUrl\s*:');
final RegExp _billingTransport = RegExp(
  r'\bDVBilling\s*\.\s*transportFor\s*\(',
);
final RegExp _billingProviderArgument = RegExp(
  r'^\s*(?:DVBillingProviderName\s*)?\.\s*([A-Za-z_$][\w$]*)\s*[,)]',
);
final RegExp _uriParse = RegExp(r'^\s*Uri\s*\.\s*(?:parse|tryParse)\s*\(');
final RegExp _uriBuild = RegExp(r'^\s*Uri\s*\.\s*(?:https|http)\s*\(');
final RegExp _rawSql = RegExp(
  r'(?:\bDV\s*\.\s*DB|\bDVDatabase\s*\(\s*\))\s*\.\s*(?:query|execute)\s*\(',
);
final RegExp _nativeImport = RegExp(
  r'''\b(?:import|export)\s+(['"])(?:dart:ffi|package:jni/[^'"]*)\1''',
);
final RegExp _nativeCall = RegExp(
  r'\bDynamicLibrary\s*\.\s*(?:open|process|executable)\s*\(|@\s*(?:ffi\s*\.\s*)?Native\s*<',
);
final RegExp _fileCall = RegExp(r'(?<![\w$])(?:File|Directory|Link)\s*\(');
final RegExp _cron = RegExp(
  r'@\s*DV(?:Backend|Client)Cron\s*\(|\bDVScheduler\s*\(',
);
final RegExp _ownNetworkCall = RegExp(
  r'(?<![\w$])(?:HttpClient\s*\(|IOClient\s*\('
  r'|(?:Raw)?(?:Secure)?Socket\s*\.\s*(?:connect|startConnect)\s*\('
  r'|RawDatagramSocket\s*\.\s*bind\s*\('
  r'|(?:Raw)?(?:Secure)?ServerSocket\s*\.\s*bind\s*\('
  r'|HttpServer\s*\.\s*(?:bind|bindSecure)\s*\('
  r'|WebSocket\s*\.\s*connect\s*\()',
);
final RegExp _ownNetworkImport = RegExp(
  r'''\b(?:import|export)\s+(['"])package:(?:http|web_socket_channel|dio)/[^'"]*\1''',
);

/// Analyses [files], path to source, and the module's `dartvel` pubspec
/// section.
DVModuleCodeAnalysis dvAnalyseModuleSources(
  Map<String, String> files, {
  Map<Object?, Object?> dartvel = const <Object?, Object?>{},
}) {
  final Set<String> secrets = <String>{};
  final Set<String> egress = <String>{};
  final Set<String> filesystem = <String>{};
  var rawSql = false;
  var nativeBindings = false;
  var cron = false;
  final List<DVModuleCodeUse> ownNetwork = <DVModuleCodeUse>[];
  final List<DVModuleCodeUse> unresolved = <DVModuleCodeUse>[];

  final List<String> paths = files.keys.toList()..sort();
  final Map<String, DVDartSourceView> views = <String, DVDartSourceView>{
    for (final String path in paths) path: dvDartSourceView(files[path]!),
  };
  final Map<String, String> constants = _moduleConstants(views.values);
  final List<_SecretHelper> helpers = _secretHelpers(views, constants);
  for (final _SecretHelper helper in helpers) {
    for (final (String file, int offset) in helper.unreadableCalls) {
      unresolved.add(
        DVModuleCodeUse(
          file: file,
          line: dvDartLineOf(files[file]!, offset),
          what: 'a secret named at runtime, passed to ${helper.name}',
        ),
      );
    }
  }
  for (final String path in paths) {
    final String source = files[path]!;
    final DVDartSourceView view = views[path]!;
    int lineOf(int offset) =>
        '\n'.allMatches(source.substring(0, offset)).length + 1;
    void unresolvedAt(int offset, String what) => unresolved.add(
      DVModuleCodeUse(file: path, line: lineOf(offset), what: what),
    );

    for (final RegExpMatch m in dvSecretReadCall.allMatches(view.masked)) {
      final List<String>? names = _valuesAt(view, m.end, constants);
      if (names != null && names.every((String n) => n.isNotEmpty)) {
        secrets.addAll(names);
        continue;
      }
      final _SecretHelper? helper = _helperReadingAt(helpers, path, m);
      if (helper == null) {
        unresolvedAt(m.start, 'a secret named at runtime');
      } else if (helper.unreadableCalls.isEmpty) {
        // Every call names a secret the build can read; those are the names
        // this read is given. A call that does not is reported where it is.
        secrets.addAll(helper.names);
      }
    }
    for (final RegExpMatch m in _bearerSecret.allMatches(view.masked)) {
      final List<String>? names = _valuesAt(view, m.end, constants);
      if (names == null || names.any((String n) => n.isEmpty)) {
        unresolvedAt(m.start, 'a bearer secret named at runtime');
      } else {
        secrets.addAll(names);
      }
    }

    for (final RegExpMatch m in _httpCall.allMatches(view.masked)) {
      final String? host =
          _hostOfArgument(view.code, m.end) ??
          // `send` takes the method first and the URL second.
          (m.group(1) == 'send' ? _hostOfSecondArgument(view, m.end) : null);
      if (host == null) {
        unresolvedAt(m.start, 'egress to a URL built at runtime');
      } else {
        egress.add(host);
      }
    }
    for (final RegExpMatch m in _baseUrl.allMatches(view.masked)) {
      if (_registersGeneratedBackend(view.masked, m.start, m.end)) continue;
      final List<String>? urls = _valuesAt(view, m.end, constants);
      final List<String?> hosts = <String?>[
        for (final String url in urls ?? const <String>[]) _hostOf(url),
      ];
      if (urls == null || hosts.contains(null)) {
        unresolvedAt(m.start, 'egress to a base URL built at runtime');
      } else {
        egress.addAll(hosts.whereType<String>());
      }
    }
    // DVBilling.transportFor sends to its provider's API hosts and refuses
    // every other destination, so the provider names the egress.
    for (final RegExpMatch m in _billingTransport.allMatches(view.masked)) {
      final String? provider = _billingProviderArgument
          .firstMatch(view.masked.substring(m.end))
          ?.group(1);
      final DVBillingProviderName? name = DVBillingProviderName.values
          .where((DVBillingProviderName n) => n.name == provider)
          .firstOrNull;
      if (name == null) {
        unresolvedAt(m.start, 'egress to a billing provider chosen at runtime');
      } else {
        egress.addAll(DVBilling.apiHostsOf(name));
      }
    }

    if (_rawSql.hasMatch(view.masked)) rawSql = true;
    if (_nativeImport.hasMatch(view.code) ||
        _nativeCall.hasMatch(view.masked)) {
      nativeBindings = true;
    }
    if (_cron.hasMatch(view.masked)) cron = true;

    for (final RegExpMatch m in _fileCall.allMatches(view.masked)) {
      final String? path = dvDartStringLiteralAt(view.code, m.end);
      final String? root = path == null ? null : _rootOf(path);
      if (root == null) {
        unresolvedAt(m.start, 'a filesystem path built at runtime');
      } else {
        filesystem.add(root);
      }
    }

    for (final RegExpMatch m in _ownNetworkCall.allMatches(view.masked)) {
      ownNetwork.add(
        DVModuleCodeUse(
          file: path,
          line: lineOf(m.start),
          what: m.group(0)!.replaceAll(RegExp(r'\s+'), ''),
        ),
      );
    }
    for (final RegExpMatch m in _ownNetworkImport.allMatches(view.code)) {
      ownNetwork.add(
        DVModuleCodeUse(file: path, line: lineOf(m.start), what: m.group(0)!),
      );
    }
  }

  // Hosts declared in the module's own pubspec are called through DV.Http
  // by name, so the name is in the code and the domain is here.
  final Object? http = dartvel['http'];
  final Object? hosts = http is Map ? http['hosts'] : null;
  if (hosts is Map) {
    for (final MapEntry<Object?, Object?> entry in hosts.entries) {
      final Object? body = entry.value;
      if (body is! Map) continue;
      final Object? baseUrl = body['baseUrl'];
      final String? host = baseUrl is String ? _hostOf(baseUrl) : null;
      if (host == null) {
        unresolved.add(
          DVModuleCodeUse(
            file: 'pubspec.yaml',
            line: 0,
            what:
                'dartvel.http.hosts.${entry.key}.baseUrl is not an absolute URL',
          ),
        );
      } else {
        egress.add(host);
      }
      // auth.bearer, the shape DVHttp.readConfig reads. bearerSecret is the
      // constructor's name for it and was never a pubspec key.
      final Object? auth = body['auth'];
      final Object? bearer = auth is Map ? auth['bearer'] : null;
      if (bearer is String && bearer.isNotEmpty) secrets.add(bearer);
    }
  }

  return DVModuleCodeAnalysis(
    uses: DVModuleCapabilities(
      secrets: secrets,
      rawSql: rawSql,
      nativeBindings: nativeBindings,
      egress: egress,
      filesystem: filesystem,
      cron: cron,
    ),
    ownNetwork: ownNetwork,
    unresolved: unresolved,
  );
}

final RegExp _generatedBackendValue = RegExp(
  r'^\s*\(\s*\)\s*=>\s*DartvelRuntime\s*\.\s*baseUrl\b',
);
final RegExp _registerRuntimeCallee = RegExp(
  r'\bDV\s*\.\s*registerRuntime\s*$',
);

/// The generated DV facade in `application.g.dart`, whose `registerRuntime`
/// takes the base URL as a callback and hands that same parameter on.
final RegExp _facadeForward = RegExp(
  r'static\s+void\s+registerRuntime\s*\(\s*\{\s*required\s+String\s+Function\s*\(\s*\)\s+baseUrl\s*,[^;{]*\}\s*\)\s*=>\s*runtime\s*\.\s*DV\s*\.\s*registerRuntime\s*\(\s*$',
);
final RegExp _forwardedBaseUrl = RegExp(r'^\s*baseUrl\s*[,)]');

/// Whether the `baseUrl:` between [start] and [end] is the generated
/// runtime handing DV its own backend: `DV.registerRuntime(baseUrl: () =>
/// DartvelRuntime.baseUrl, ...)`, which every generated client writes.
///
/// That address is the application's backend, which a module reaches through
/// the calls Dartvel generates for it and which no grant names. Both halves
/// are required: the same value given to a declared host is a host the build
/// cannot read, and a registration pointed at anything else redirects every
/// generated call.
bool _registersGeneratedBackend(String masked, int start, int end) {
  // The facade forwarding its own parameter names no host; the call that
  // supplies the value is the generated registration checked below.
  if (_forwardedBaseUrl.hasMatch(masked.substring(end)) &&
      _facadeForward.hasMatch(masked.substring(0, start))) {
    return true;
  }
  if (!_generatedBackendValue.hasMatch(masked.substring(end))) return false;
  var depth = 0;
  for (var i = start - 1; i >= 0; i--) {
    final String c = masked[i];
    if (c == ')' || c == ']' || c == '}') depth++;
    if (c == '(' || c == '[' || c == '{') {
      if (depth == 0) {
        return c == '(' &&
            _registerRuntimeCallee.hasMatch(masked.substring(0, i));
      }
      depth--;
    }
  }
  return false;
}

String? _hostOfArgument(String code, int offset) {
  final String rest = code.substring(offset);
  final RegExpMatch? parse = _uriParse.firstMatch(rest);
  if (parse != null) {
    final String? url = dvDartStringLiteralAt(code, offset + parse.end);
    return url == null ? null : _hostOf(url);
  }
  final RegExpMatch? build = _uriBuild.firstMatch(rest);
  if (build != null) {
    final String? authority = dvDartStringLiteralAt(code, offset + build.end);
    if (authority == null) return null;
    return _hostOf('https://$authority');
  }
  final String? url = dvDartStringLiteralAt(code, offset);
  return url == null ? null : _hostOf(url);
}

/// The host of the argument after the first, found by the first top-level
/// comma in [view.masked], where strings cannot contain one.
String? _hostOfSecondArgument(DVDartSourceView view, int offset) {
  var depth = 0;
  for (var i = offset; i < view.masked.length; i++) {
    final String c = view.masked[i];
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') {
      if (depth == 0) return null;
      depth--;
    }
    if (c == ',' && depth == 0) return _hostOfArgument(view.code, i + 1);
  }
  return null;
}

/// The named root of a literal path: its first segment, with a leading slash
/// kept for an absolute one. Null when the path climbs out or is empty.
String? _rootOf(String path) {
  if (path.isEmpty || path.contains(r'\')) return null;
  final bool absolute = path.startsWith('/');
  final List<String> segments = p.posix
      .normalize(path)
      .split('/')
      .where((String s) => s.isNotEmpty && s != '.')
      .toList();
  if (segments.isEmpty) return absolute ? '/' : null;
  if (segments.first == '..') return null;
  return absolute ? '/${segments.first}' : segments.first;
}

/// Analyses the module project at [moduleRoot]: every Dart file under `lib`,
/// `bin` and `hook`, generated or not, and its pubspec.
///
/// Nothing that looks generated is skipped. An installed module's generated
/// files came from its publisher like the rest of it, so skipping
/// `lib/dartvel_client/` or `*.g.dart` would be a directory where a socket is
/// never asked about.
DVModuleCodeAnalysis dvAnalyseModuleProject(String moduleRoot) {
  final Map<String, String> files = <String, String>{};
  for (final String dir in const <String>['lib', 'bin', 'hook']) {
    final Directory directory = Directory(p.join(moduleRoot, dir));
    if (!directory.existsSync()) continue;
    for (final FileSystemEntity entity in directory.listSync(
      recursive: true,
      followLinks: true,
    )) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String rel = p
          .relative(entity.path, from: moduleRoot)
          .replaceAll(r'\', '/');
      files[rel] = entity.readAsStringSync();
    }
  }
  return dvAnalyseModuleSources(
    files,
    dartvel: dvModuleDartvelSection(moduleRoot),
  );
}

/// The `dartvel` section of the pubspec at [root], or an empty map.
Map<Object?, Object?> dvModuleDartvelSection(String root) {
  final File file = File(p.join(root, 'pubspec.yaml'));
  if (!file.existsSync()) return const <Object?, Object?>{};
  try {
    final Object? doc = loadYaml(file.readAsStringSync());
    final Object? section = doc is Map ? doc['dartvel'] : null;
    return section is Map ? section : const <Object?, Object?>{};
  } on Object {
    return const <Object?, Object?>{};
  }
}

final RegExp _constString = RegExp(
  r'\bconst\s+String\s+([A-Za-z_$][\w$]*)\s*=',
);
final RegExp _identifierArgument = RegExp(
  r'^\s*(?:([A-Z][\w$]*)\s*\.\s*)?([A-Za-z_$][\w$]*)\s*(?=[,)\]}]|$)',
);
final RegExp _choiceArgument = RegExp(
  r'^\s*[\w$.!\s]+?\?\s*(?:([A-Z][\w$]*)\s*\.\s*)?([A-Za-z_$][\w$]*)\s*:'
  r'\s*(?:([A-Z][\w$]*)\s*\.\s*)?([A-Za-z_$][\w$]*)\s*(?=[,)\]}])',
);

/// Words that may stand before a name without declaring it.
const Set<String> _notDeclarations = <String>{
  'return', 'await', 'yield', 'throw', 'else', 'case', 'in', 'is', 'as',
  'new', 'assert', 'const', 'default', 'do', 'when', 'and', 'or', 'not',
};

/// The `const String` names the module declares with a plain literal, and
/// nowhere declares again.
///
/// A name read at a call is trusted only when the module gives it exactly
/// one meaning: one literal value, however many constants of that name say
/// it, and no parameter, variable, field or getter of the same name anywhere
/// in the module that could stand in for it inside some scope. Anything else
/// leaves the use unresolved, as a name read at runtime always was.
Map<String, String> _moduleConstants(Iterable<DVDartSourceView> views) {
  final Map<String, Set<String>> values = <String, Set<String>>{};
  final Set<String> refused = <String>{};
  final Map<String, int> constDeclarations = <String, int>{};
  for (final DVDartSourceView view in views) {
    for (final RegExpMatch m in _constString.allMatches(view.masked)) {
      final String name = m.group(1)!;
      constDeclarations[name] = (constDeclarations[name] ?? 0) + 1;
      final String? literal = dvDartStringLiteralAt(view.code, m.end);
      // The literal must be the whole value: `'a' + b` is not 'a'.
      final bool whole =
          literal != null &&
          RegExp(r'^\s*(?:r?(?:"[^"]*"|' "'[^']*'" r'))\s*;').hasMatch(
            view.code.substring(m.end),
          );
      if (!whole) {
        refused.add(name);
      } else {
        (values[name] ??= <String>{}).add(literal);
      }
    }
  }
  final Map<String, String> constants = <String, String>{};
  for (final MapEntry<String, Set<String>> entry in values.entries) {
    final String name = entry.key;
    if (refused.contains(name) || entry.value.length != 1) continue;
    final RegExp declared = RegExp(
      r'(?:\b([A-Za-z_$][\w$]*)(?:<[^;{}()=]*>)?\??\s+|\bthis\s*\.\s*)'
      '${RegExp.escape(name)}'
      r'(?![\w$])',
    );
    var others = 0;
    for (final DVDartSourceView view in views) {
      for (final RegExpMatch m in declared.allMatches(view.masked)) {
        final String? word = m.group(1);
        if (word != null && _notDeclarations.contains(word)) continue;
        others++;
      }
    }
    // Each constant of the name is itself one `String name` match.
    if (others > constDeclarations[name]!) continue;
    constants[name] = entry.value.single;
  }
  return constants;
}

/// The value or values the argument at [offset] can have: a literal; a
/// constant from [constants], bare or through its class (`Config.name`); or
/// `condition ? a : b` where both sides are one of those. Null when the
/// build cannot read it.
List<String>? _valuesAt(
  DVDartSourceView view,
  int offset,
  Map<String, String> constants,
) {
  final String? literal = dvDartStringLiteralAt(view.code, offset);
  if (literal != null) return <String>[literal];
  final String rest = view.masked.substring(offset);
  final RegExpMatch? name = _identifierArgument.firstMatch(rest);
  if (name != null) {
    final String? value = constants[name.group(2)!];
    return value == null ? null : <String>[value];
  }
  final RegExpMatch? choice = _choiceArgument.firstMatch(rest);
  if (choice != null) {
    final String? first = constants[choice.group(2)!];
    final String? second = constants[choice.group(4)!];
    if (first == null || second == null) return null;
    return <String>[first, second];
  }
  return null;
}

/// A library-private function or method that reads a secret named by its one
/// `String` parameter, with every name it is called with.
///
/// Why this is followed at build time rather than checked at run time
/// (DV-MODULE-002): a runtime check has to know which module's code asked for
/// the secret, and nothing in a running Dartvel process can say that soundly.
/// A zone is set by whoever called in, and a parent calls a module's
/// libraries directly, from its own zone; a stack trace names the calling
/// library only in builds that keep frame names, and none survive
/// `--obfuscate`, `--split-debug-info` or the web. A check that cannot say who
/// is asking either refuses the parent or admits the module.
///
/// A private helper the build can follow instead. Dart privacy is per
/// library, so every call is in this library's files, which the build reads:
/// when each call passes a name the build can read, those are the names the
/// helper reads, exactly as if each call site had read its secret itself. A
/// public helper is not followed, because any package -- another module
/// among them -- could hand it a name this module was granted.
class _SecretHelper {
  _SecretHelper(this.name, this.parameter, this.file, this.bodyStart,
      this.bodyEnd);

  final String name;
  final String parameter;
  final String file;
  final int bodyStart;
  final int bodyEnd;

  /// The names the calls pass, when every call is readable.
  final Set<String> names = <String>{};

  /// Calls whose argument the build cannot read, and tear-offs: a helper
  /// handed out as a value is called with whatever the holder passes.
  final List<(String, int)> unreadableCalls = <(String, int)>[];
}

final RegExp _helperDeclaration = RegExp(
  r'(?<![\w$.])(_[A-Za-z0-9_$]*)\s*\(\s*(?:final\s+)?String\s+'
  r'([A-Za-z_$][\w$]*)\s*\)\s*(=>|\{)',
);
final RegExp _partDirective = RegExp(r'''\bpart\s+(['"])([^'"]+)\1\s*;''');
final RegExp _partOfDirective = RegExp(r'\bpart\s+of\b');

/// Each file's library: the file that declares it a `part`, or itself.
Map<String, String> _librariesOf(Map<String, DVDartSourceView> views) {
  final Map<String, String> library = <String, String>{
    for (final String path in views.keys) path: path,
  };
  for (final MapEntry<String, DVDartSourceView> entry in views.entries) {
    for (final RegExpMatch m in _partDirective.allMatches(entry.value.code)) {
      final String part = p.posix.normalize(
        p.posix.join(p.posix.dirname(entry.key), m.group(2)!),
      );
      final DVDartSourceView? partView = views[part];
      // A file named as a part that does not say `part of` is not one; the
      // compiler refuses it, and the build must not join two libraries.
      if (partView == null || !_partOfDirective.hasMatch(partView.masked)) {
        continue;
      }
      library[part] = entry.key;
    }
  }
  return library;
}

/// The end of the body starting at [start] (`{` or the first character
/// after `=>`), in [masked], where strings and comments cannot hold a
/// bracket.
int? _bodyEnd(String masked, int start, {required bool block}) {
  var depth = 0;
  for (var i = start; i < masked.length; i++) {
    final String c = masked[i];
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') {
      depth--;
      if (block && depth == 0) return i + 1;
      if (depth < 0) return null;
    }
    if (!block && c == ';' && depth == 0) return i + 1;
  }
  return null;
}

/// Whether every mention of [helper]'s parameter in its body is one the
/// value cannot change through: the name argument of a secret read, or a
/// member read on it. An assignment, a closure parameter of the same name,
/// or any other mention refuses the helper.
bool _parameterOnlyRead(_SecretHelper helper, DVDartSourceView view) {
  final Set<int> readArguments = <int>{
    for (final RegExpMatch m in dvSecretReadCall.allMatches(
      view.masked.substring(0, helper.bodyEnd),
    ))
      if (m.start >= helper.bodyStart) ..._argumentIdentifierAt(view, m.end),
  };
  final RegExp mention = RegExp(
    '(?<![\\w\$])${RegExp.escape(helper.parameter)}(?![\\w\$])',
  );
  // The code view keeps string contents, so `${name = ...}` inside an
  // interpolation is seen too.
  final String body = view.code.substring(helper.bodyStart, helper.bodyEnd);
  for (final RegExpMatch m in mention.allMatches(body)) {
    final int at = helper.bodyStart + m.start;
    if (readArguments.contains(at)) continue;
    final String before = view.code.substring(0, at).trimRight();
    if (before.endsWith('.') && !before.endsWith('..')) continue;
    final String after = view.code.substring(at + m.end - m.start);
    if (RegExp(r'^\s*\??\.\s*[A-Za-z_$]').hasMatch(after) &&
        !RegExp(r'^\s*\??\.\s*[A-Za-z_$][\w$]*\s*(?:=(?!=)|\+=|\?\?=)')
            .hasMatch(after)) {
      continue;
    }
    return false;
  }
  return true;
}

/// The offset of a bare identifier that is the whole first argument at
/// [offset], as a one-element list, or nothing.
List<int> _argumentIdentifierAt(DVDartSourceView view, int offset) {
  final RegExpMatch? m = RegExp(r'^(\s*)[A-Za-z_$][\w$]*\s*[,)]')
      .firstMatch(view.masked.substring(offset));
  return m == null ? const <int>[] : <int>[offset + m.group(1)!.length];
}

/// Every private secret-reading helper in the module, with its calls read.
List<_SecretHelper> _secretHelpers(
  Map<String, DVDartSourceView> views,
  Map<String, String> constants,
) {
  final Map<String, String> libraryOf = _librariesOf(views);
  final List<_SecretHelper> found = <_SecretHelper>[];
  final Map<(String, String), int> declarations = <(String, String), int>{};
  for (final MapEntry<String, DVDartSourceView> entry in views.entries) {
    final DVDartSourceView view = entry.value;
    for (final RegExpMatch m in _helperDeclaration.allMatches(view.masked)) {
      final String name = m.group(1)!;
      final (String, String) key = (libraryOf[entry.key]!, name);
      declarations[key] = (declarations[key] ?? 0) + 1;
      final bool block = m.group(3) == '{';
      final int start = block ? m.end - 1 : m.end;
      final int? end = _bodyEnd(view.masked, start, block: block);
      if (end == null) continue;
      final bool readsParameter = dvSecretReadCall
          .allMatches(view.masked.substring(0, end))
          .where((RegExpMatch r) => r.start >= start)
          .any((RegExpMatch r) {
            final List<int> at = _argumentIdentifierAt(view, r.end);
            return at.isNotEmpty &&
                view.masked.startsWith(m.group(2)!, at.single) &&
                !RegExp(r'^[\w$]').hasMatch(
                  view.masked.substring(at.single + m.group(2)!.length),
                );
          });
      if (!readsParameter) continue;
      found.add(_SecretHelper(name, m.group(2)!, entry.key, start, end));
    }
  }

  final List<_SecretHelper> helpers = <_SecretHelper>[];
  for (final _SecretHelper helper in found) {
    final String library = libraryOf[helper.file]!;
    // Two private declarations of one name in a library are two scopes the
    // build cannot tell apart by reading.
    if (declarations[(library, helper.name)] != 1) continue;
    if (!_parameterOnlyRead(helper, views[helper.file]!)) continue;
    final RegExp mention = RegExp(
      '(?<![\\w\$])${RegExp.escape(helper.name)}(?![\\w\$])',
    );
    for (final MapEntry<String, DVDartSourceView> entry in views.entries) {
      if (libraryOf[entry.key] != library) continue;
      final DVDartSourceView view = entry.value;
      for (final RegExpMatch m in mention.allMatches(view.code)) {
        final bool isDeclaration = entry.key == helper.file &&
            _helperDeclaration.matchAsPrefix(view.masked, m.start) != null;
        if (isDeclaration) continue;
        final RegExpMatch? open =
            RegExp(r'^\s*\(').firstMatch(view.masked.substring(m.end));
        final List<String>? names = open == null
            ? null
            : _valuesAt(view, m.end + open.end, constants);
        if (names == null || names.any((String n) => n.isEmpty)) {
          helper.unreadableCalls.add((entry.key, m.start));
        } else {
          helper.names.addAll(names);
        }
      }
    }
    helpers.add(helper);
  }
  return helpers;
}

/// The helper whose parameter is the name argument of the secret read [read]
/// in [file], or null.
_SecretHelper? _helperReadingAt(
  List<_SecretHelper> helpers,
  String file,
  RegExpMatch read,
) {
  for (final _SecretHelper helper in helpers) {
    if (helper.file != file ||
        read.start < helper.bodyStart ||
        read.start >= helper.bodyEnd) {
      continue;
    }
    final String rest = read.input.substring(read.end);
    if (RegExp(
      '^\\s*${RegExp.escape(helper.parameter)}\\s*[,)]',
    ).hasMatch(rest)) {
      return helper;
    }
  }
  return null;
}
