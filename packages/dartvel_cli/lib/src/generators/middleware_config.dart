/// What a route's `middleware:` list means once groups, the global list and
/// exclusions are applied.
///
/// A route declares `[DVMiddlewares.group('admin'), DVMiddlewares.use('role',
/// args: ['editor']), DVMiddlewares.without(DVMiddlewares.rateLimit)]`; the
/// generated route carries one flat, ordered list of tokens. The order is
/// decided here, at build time, so two builds of one source can never
/// disagree about what runs first:
///
///  1. the project's `dartvel.middleware.global` list (backend functions only);
///  2. the route's own list, in the order written;
///  3. each group replaced in place by its members, in the group's order, and
///     a group inside a group the same way;
///  4. a token that already appeared is dropped, the first one wins;
///  5. every `without(...)` removes its target wherever it came from.
///
/// Groups and the global list live in `pubspec.yaml`:
///
/// ```yaml
/// dartvel:
///   middleware:
///     global: [requestLogging]
///     groups:
///       admin: [auth, "role:admin"]
///       secure: ["@admin", securityHeaders]
/// ```
///
/// An entry is a built-in key (`auth`), an application middleware with
/// arguments (`role:admin,editor`) or another group (`@admin`).
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVMiddlewareToken, dvIsMiddlewareName, dvMiddlewareKeysAll;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'annotation_args.dart';
import 'model_rules.dart' show dvDartStringLiteral;

/// One entry of a middleware list.
class DVMiddlewareEntry {
  const DVMiddlewareEntry._(this.kind, this.name, this.arguments);

  /// `DVMiddlewares.auth`.
  const DVMiddlewareEntry.builtin(String name)
      : this._(DVMiddlewareEntryKind.builtin, name, const <String>[]);

  /// `DVMiddlewares.use('role', args: [...])`.
  const DVMiddlewareEntry.application(String name, List<String> arguments)
      : this._(DVMiddlewareEntryKind.application, name, arguments);

  /// `DVMiddlewares.group('admin')`.
  const DVMiddlewareEntry.group(String name)
      : this._(DVMiddlewareEntryKind.group, name, const <String>[]);

  /// `DVMiddlewares.without(...)`: [name] and [arguments] say what to remove,
  /// and [removes] says which kind of entry that is.
  const DVMiddlewareEntry.without(
    DVMiddlewareEntryKind removes,
    String name,
    List<String> arguments,
  ) : this._(
          removes == DVMiddlewareEntryKind.builtin
              ? DVMiddlewareEntryKind.withoutBuiltin
              : removes == DVMiddlewareEntryKind.group
                  ? DVMiddlewareEntryKind.withoutGroup
                  : DVMiddlewareEntryKind.withoutApplication,
          name,
          arguments,
        );

  final DVMiddlewareEntryKind kind;
  final String name;
  final List<String> arguments;
}

enum DVMiddlewareEntryKind {
  builtin,
  application,
  group,
  withoutBuiltin,
  withoutApplication,
  withoutGroup,
}

/// The project's `dartvel.middleware` block.
class DVMiddlewareConfig {
  const DVMiddlewareConfig({
    this.global = const <DVMiddlewareEntry>[],
    this.groups = const <String, List<DVMiddlewareEntry>>{},
  });

  /// No global list and no groups.
  static const DVMiddlewareConfig empty = DVMiddlewareConfig();

  /// Run first on every backend function.
  final List<DVMiddlewareEntry> global;

  /// Named lists.
  final Map<String, List<DVMiddlewareEntry>> groups;
}

/// Reads `dartvel.middleware` from the pubspec in [root].
///
/// A block that cannot be run fails the build: a mis-typed group name dropped
/// quietly would leave routes running without the guard the pubspec says they
/// have.
DVMiddlewareConfig dvReadMiddlewareConfig(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return DVMiddlewareConfig.empty;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return DVMiddlewareConfig.empty;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return DVMiddlewareConfig.empty;
  final Object? block = dartvel['middleware'];
  if (block == null) return DVMiddlewareConfig.empty;
  if (block is! YamlMap) {
    throw StateError(
      'dartvel: dartvel.middleware in pubspec.yaml has to be a map with '
      '"global" and "groups".',
    );
  }
  for (final Object? key in block.keys) {
    if (key != 'global' && key != 'groups') {
      throw StateError(
        'dartvel: dartvel.middleware has no "$key". It takes "global" (a list) '
        'and "groups" (a map of lists).',
      );
    }
  }
  List<DVMiddlewareEntry> list(Object? value, String where) {
    if (value == null) return const <DVMiddlewareEntry>[];
    if (value is! YamlList) {
      throw StateError('dartvel: $where in pubspec.yaml has to be a list.');
    }
    return <DVMiddlewareEntry>[
      for (final Object? item in value) _entryFromPubspec('$item', where),
    ];
  }

  final Map<String, List<DVMiddlewareEntry>> groups =
      <String, List<DVMiddlewareEntry>>{};
  final Object? rawGroups = block['groups'];
  if (rawGroups != null) {
    if (rawGroups is! YamlMap) {
      throw StateError(
        'dartvel: dartvel.middleware.groups in pubspec.yaml has to be a map '
        'of group name to list.',
      );
    }
    for (final MapEntry<Object?, Object?> group in rawGroups.entries) {
      final String name = '${group.key}';
      if (!dvIsMiddlewareName(name)) {
        throw StateError(
          'dartvel: "$name" is not a group name. It starts with a lower case '
          'letter and holds letters, digits and underscores.',
        );
      }
      groups[name] = list(group.value, 'dartvel.middleware.groups.$name');
    }
  }
  final DVMiddlewareConfig config = DVMiddlewareConfig(
    global: list(block['global'], 'dartvel.middleware.global'),
    groups: groups,
  );
  for (final MapEntry<String, List<DVMiddlewareEntry>> group in groups.entries) {
    // Resolves each group alone, so an unknown reference or a cycle is found
    // whether or not a route uses the group.
    dvResolveMiddleware(
      <DVMiddlewareEntry>[DVMiddlewareEntry.group(group.key)],
      config,
      where: 'dartvel.middleware.groups.${group.key}',
    );
  }
  return config;
}

DVMiddlewareEntry _entryFromPubspec(String text, String where) {
  final String entry = text.trim();
  if (entry.startsWith('@')) {
    final String name = entry.substring(1);
    if (!dvIsMiddlewareName(name)) {
      throw StateError('dartvel: "$entry" in $where is not a group reference.');
    }
    return DVMiddlewareEntry.group(name);
  }
  final int colon = entry.indexOf(':');
  final String name = colon < 0 ? entry : entry.substring(0, colon);
  if (!dvIsMiddlewareName(name)) {
    throw StateError(
      'dartvel: "$entry" in $where is not a middleware. Write a built-in key '
      '(auth), an application middleware with arguments (role:admin) or a '
      'group (@admin).',
    );
  }
  if (colon < 0) {
    return dvMiddlewareKeysAll.contains(name)
        ? DVMiddlewareEntry.builtin(name)
        : DVMiddlewareEntry.application(name, const <String>[]);
  }
  final String rest = entry.substring(colon + 1);
  return DVMiddlewareEntry.application(
    name,
    rest.isEmpty ? const <String>[] : rest.split(','),
  );
}

/// The entries of a `middleware: [...]` list body (what is between the
/// brackets) as `@DVPage` or `@DVBackendFunction` wrote them.
///
/// Throws when an entry is not one of the typed forms, because the generator
/// reads the literal: anything it cannot read it cannot order.
List<DVMiddlewareEntry> dvParseMiddlewareList(String body, {String where = 'a middleware list'}) {
  final List<DVMiddlewareEntry> entries = <DVMiddlewareEntry>[];
  for (final String raw in dvSplitArgs(body)) {
    final String text = raw.trim();
    if (text.isEmpty) continue;
    entries.add(_parseEntry(text, where));
  }
  return entries;
}

DVMiddlewareEntry _parseEntry(String text, String where) {
  final RegExpMatch? without =
      RegExp(r'^DVMiddlewares\.without\(([\s\S]*)\)$').firstMatch(text);
  if (without != null) {
    final DVMiddlewareEntry inner = _parseEntry(without.group(1)!.trim(), where);
    if (inner.kind == DVMiddlewareEntryKind.builtin ||
        inner.kind == DVMiddlewareEntryKind.application ||
        inner.kind == DVMiddlewareEntryKind.group) {
      return DVMiddlewareEntry.without(inner.kind, inner.name, inner.arguments);
    }
    throw StateError(
      'dartvel: DVMiddlewares.without in $where takes one middleware to '
      'remove, not another without.',
    );
  }
  final RegExpMatch? group = RegExp(
    r'''^DVMiddlewares\.group\(\s*(['"][^'"]*['"])\s*\)$''',
  ).firstMatch(text);
  if (group != null) {
    final String name = dvDartStringLiteral(group.group(1)!) ?? '';
    return DVMiddlewareEntry.group(name);
  }
  final RegExpMatch? use = RegExp(
    r'^DVMiddlewares\.use\(\s*([\s\S]*)\)$',
  ).firstMatch(text);
  if (use != null) {
    final List<String> parts = dvSplitArgs(use.group(1)!);
    final String name = parts.isEmpty ? '' : dvDartStringLiteral(parts.first.trim()) ?? '';
    if (!dvIsMiddlewareName(name)) {
      throw StateError(
        "dartvel: DVMiddlewares.use in $where takes the middleware's name as "
        "a string literal, like DVMiddlewares.use('role', args: ['admin']).",
      );
    }
    final List<String> arguments = <String>[];
    for (final String part in parts.skip(1)) {
      final RegExpMatch? named =
          RegExp(r'^args\s*:\s*(?:const\s+)?(?:<\s*String\s*>\s*)?\[([\s\S]*)\]$').firstMatch(part.trim());
      if (named == null) {
        throw StateError(
          'dartvel: DVMiddlewares.use($name) in $where takes only args: '
          "['...'], a list of string literals.",
        );
      }
      for (final String item in dvSplitArgs(named.group(1)!)) {
        if (item.trim().isEmpty) continue;
        final String? value = dvDartStringLiteral(item.trim());
        if (value == null) {
          throw StateError(
            'dartvel: an argument of DVMiddlewares.use($name) in $where is '
            '`${item.trim()}`, which is not a string literal. The generator '
            'reads the literal at build time, so it cannot follow a variable.',
          );
        }
        arguments.add(value);
      }
    }
    if (dvMiddlewareKeysAll.contains(name)) {
      throw StateError(
        'dartvel: DVMiddlewares.use(\'$name\') in $where names a built-in '
        'middleware. Write DVMiddlewares.$name.',
      );
    }
    return DVMiddlewareEntry.application(name, arguments);
  }
  final RegExpMatch? builtin =
      RegExp(r'^DVMiddlewares\.([A-Za-z_][A-Za-z0-9_]*)$').firstMatch(text);
  if (builtin != null) return DVMiddlewareEntry.builtin(builtin.group(1)!);
  throw StateError(
    'dartvel: unsupported middleware annotation in $where. Use typed '
    'DVMiddlewares constants: DVMiddlewares.auth, '
    "DVMiddlewares.use('role', args: ['admin']), DVMiddlewares.group('name') "
    'or DVMiddlewares.without(...). Found `$text`.',
  );
}

/// [entries] resolved against [config] to the flat list of tokens the
/// generated route carries.
///
/// [global] puts the project's global list first; pass it for backend
/// functions. [where] names the declaration in refusals.
List<String> dvResolveMiddleware(
  List<DVMiddlewareEntry> entries,
  DVMiddlewareConfig config, {
  bool global = false,
  String where = 'a middleware list',
}) {
  final List<DVMiddlewareEntry> all = <DVMiddlewareEntry>[
    if (global) ...config.global,
    ...entries,
  ];
  final List<String> tokens = <String>[];
  final List<DVMiddlewareEntry> removals = <DVMiddlewareEntry>[];

  void expand(DVMiddlewareEntry entry, List<String> path) {
    switch (entry.kind) {
      case DVMiddlewareEntryKind.builtin:
        tokens.add(entry.name);
      case DVMiddlewareEntryKind.application:
        tokens.add(DVMiddlewareToken(entry.name, entry.arguments).encoded);
      case DVMiddlewareEntryKind.group:
        final List<DVMiddlewareEntry>? members = config.groups[entry.name];
        if (members == null) {
          final String known = config.groups.keys.isEmpty
              ? 'none are declared'
              : 'declared: ${config.groups.keys.join(', ')}';
          throw StateError(
            'dartvel: DVMiddlewares.group("${entry.name}") in $where names a '
            'group that does not exist ($known). Declare it under '
            'dartvel.middleware.groups in pubspec.yaml.',
          );
        }
        if (path.contains(entry.name)) {
          throw StateError(
            'dartvel: the middleware group "${entry.name}" contains itself '
            '(${<String>[...path, entry.name].join(' -> ')}).',
          );
        }
        for (final DVMiddlewareEntry member in members) {
          expand(member, <String>[...path, entry.name]);
        }
      case DVMiddlewareEntryKind.withoutBuiltin:
      case DVMiddlewareEntryKind.withoutApplication:
      case DVMiddlewareEntryKind.withoutGroup:
        removals.add(entry);
    }
  }

  for (final DVMiddlewareEntry entry in all) {
    expand(entry, const <String>[]);
  }

  // The names and exact tokens the exclusions remove.
  final Set<String> removedNames = <String>{};
  final Set<String> removedTokens = <String>{};
  for (final DVMiddlewareEntry removal in removals) {
    switch (removal.kind) {
      case DVMiddlewareEntryKind.withoutBuiltin:
        removedNames.add(removal.name);
      case DVMiddlewareEntryKind.withoutApplication:
        if (removal.arguments.isEmpty) {
          removedNames.add(removal.name);
        } else {
          removedTokens.add(DVMiddlewareToken(removal.name, removal.arguments).encoded);
        }
      case DVMiddlewareEntryKind.withoutGroup:
        final List<String> members = dvResolveMiddleware(
          <DVMiddlewareEntry>[DVMiddlewareEntry.group(removal.name)],
          config,
          where: where,
        );
        for (final String member in members) {
          removedTokens.add(member);
        }
      case DVMiddlewareEntryKind.builtin:
      case DVMiddlewareEntryKind.application:
      case DVMiddlewareEntryKind.group:
        break;
    }
  }

  final Set<String> seen = <String>{};
  return <String>[
    for (final String token in tokens)
      if (!removedTokens.contains(token) &&
          !removedNames.contains(DVMiddlewareToken.parse(token).name) &&
          seen.add(token))
        token,
  ];
}
