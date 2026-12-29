/// Interface text changed in Studio, served without a rebuild.
///
/// A build compiles each language's catalogue (`lib/l10n/app_<locale>.arb`,
/// which `dartvel i18n extract` writes) into the project graph, under `i18n`.
/// Studio's Translations screen stores a change to one string of one language
/// in the application's database. Everything that shows interface text then
/// resolves a key the same way:
///
/// 1. the change stored for that language,
/// 2. the compiled text for that language,
/// 3. the change stored for the default language,
/// 4. the compiled text for the default language.
///
/// The server render applies the changes to the page it serves (whole text
/// nodes and the `title`/`aria-label`/`alt`/`placeholder` labels that are
/// exactly a compiled string), and writes them into the page for the client,
/// which also fetches one JSON per language from [dvInterfaceTextPath] with
/// an ETag: never a request per string.
///
/// A change that drops or renames a placeholder the compiled string has is
/// refused: the page that fills `{name}` in would print the braces, or lose
/// the value, and nothing would say why.
library dartvel.i18n.interface_text;

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../../dartvel.dart' show DVAuthAuthorization;
import '../admin/studio_platforms.dart'
    show dvStudioSaveSetting, dvStudioSetting;
import '../content/content_workflow.dart';
import '../database/adapter.dart';
import '../http/wintercg.dart';
import '../web/asset_source.dart' show DVAssetFile, DVAssetSources;
import '../web/document_slots.dart' show dvBodyEndInsertionPoint;
import '../web/rendered_page_cache.dart' show dvPurgeRenderedPages;
import 'plural_rules.dart' show dvPluralCategory;

/// Where the client reads one language's changed interface text:
/// `/_dartvel/i18n/<locale>.json`.
const String dvInterfaceTextPath = '/_dartvel/i18n';

/// The id of the JSON block the server render writes into a page it changed,
/// so the client applies the same text from its first frame.
const String dvInterfaceTextElementId = 'dartvel-interface-text';

/// The content workflow kind one language's changed text is versioned under:
/// the workflow's "translation catalog" document, one per language, its id
/// the language tag.
const String dvInterfaceTextKind = 'catalog';

/// The Studio setting (a row of `dartvel_studio_settings`) listing the
/// languages added in Studio beyond the compiled ones.
const String dvInterfaceLocalesSetting = 'i18n.locales';

/// One language's changed interface text: the document a
/// [DVContentWorkflow] of kind [dvInterfaceTextKind] versions. Every save is
/// a published version, so a change has its author, its history and a
/// rollback, as a page or a scene does.
class DVInterfaceTextChanges {
  const DVInterfaceTextChanges({required this.locale, required this.texts});

  factory DVInterfaceTextChanges.fromJson(Map<String, Object?> json) {
    final Object? texts = json['texts'];
    return DVInterfaceTextChanges(
      locale: '${json['locale'] ?? ''}',
      texts: <String, String>{
        if (texts is Map)
          for (final MapEntry<Object?, Object?> e in texts.entries)
            '${e.key}': '${e.value ?? ''}',
      },
    );
  }

  final String locale;

  /// The changed text, by key.
  final Map<String, String> texts;

  Map<String, Object?> toJson() => <String, Object?>{
    'locale': locale,
    'texts': <String, Object?>{
      for (final String key in texts.keys.toList()..sort()) key: texts[key],
    },
  };
}

/// Who may change interface text: whoever Studio let in, unless the
/// application registered its own `edit`/`publish` policy for
/// [DVInterfaceTextChanges], which is then asked as everywhere else.
final class _DVStudioTextWrites extends DVAuthAuthorization {
  const _DVStudioTextWrites();

  @override
  Future<bool> can<TUser, TResource>(
    TUser user,
    String action,
    TResource resource,
  ) async {
    if (registeredPolicies.contains('$action:DVInterfaceTextChanges')) {
      return super.can<TUser, TResource>(user, action, resource);
    }
    return true;
  }
}

/// The catalogues a build compiled: the default language and every
/// language's messages by key.
class DVCompiledCatalogues {
  const DVCompiledCatalogues({
    this.defaultLocale = 'en',
    this.messages = const <String, Map<String, String>>{},
  });

  final String defaultLocale;
  final Map<String, Map<String, String>> messages;

  /// The compiled languages, the default first.
  List<String> get locales => <String>[
    defaultLocale,
    ...(messages.keys.where((String l) => l != defaultLocale).toList()..sort()),
  ];

  /// Every key any compiled language has, sorted.
  List<String> get keys =>
      <String>{for (final Map<String, String> m in messages.values) ...m.keys}
          .toList()
        ..sort();

  /// The graph's `i18n` value.
  factory DVCompiledCatalogues.fromJson(Object? json) {
    if (json is! Map) return const DVCompiledCatalogues();
    final Object? raw = json['messages'];
    final Map<String, Map<String, String>> messages =
        <String, Map<String, String>>{};
    if (raw is Map) {
      for (final MapEntry<Object?, Object?> locale in raw.entries) {
        final Object? entries = locale.value;
        if (entries is! Map) continue;
        messages['${locale.key}'] = <String, String>{
          for (final MapEntry<Object?, Object?> e in entries.entries)
            if (e.value is String) '${e.key}': e.value! as String,
        };
      }
    }
    final Object? fallback = json['defaultLocale'];
    return DVCompiledCatalogues(
      defaultLocale: fallback is String && fallback.isNotEmpty
          ? fallback
          : (messages.containsKey('en') || messages.isEmpty
                ? 'en'
                : (messages.keys.toList()..sort()).first),
      messages: messages,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'defaultLocale': defaultLocale,
    'messages': messages,
  };

  /// The catalogues the graph under [root] carries; none when it has none.
  static DVCompiledCatalogues fromGraph(String? root) {
    if (root == null) return const DVCompiledCatalogues();
    try {
      final DVAssetFile? file = DVAssetSources.at(root).file('graph.json');
      if (file == null) return const DVCompiledCatalogues();
      final Object? decoded = jsonDecode(utf8.decode(file.bytes()));
      return DVCompiledCatalogues.fromJson(
        decoded is Map ? decoded['i18n'] : null,
      );
    } on Object {
      return const DVCompiledCatalogues();
    }
  }
}

/// The arguments of an ICU message by name, each with its kind: `''` for a
/// plain `{name}`, or `plural`, `select`, `selectordinal`, `number`, `date`.
///
/// Arguments inside plural and select branches count too. Text in
/// apostrophes (`'{literal}'`) is not an argument. Throws [FormatException]
/// on an unbalanced brace.
Map<String, String> dvMessageArguments(String message) {
  final Map<String, String> found = <String, String>{};
  final int end = _parseMessage(message, 0, found, nested: false);
  if (end != message.length) {
    throw FormatException('A "}" closes nothing.', message, end);
  }
  return found;
}

/// Parses text from [start] until an unmatched `}` (when [nested]) or the end.
int _parseMessage(
  String s,
  int start,
  Map<String, String> found, {
  required bool nested,
}) {
  int i = start;
  while (i < s.length) {
    final String c = s[i];
    if (c == "'") {
      // '' is an apostrophe; '{...' quotes up to the next apostrophe.
      if (i + 1 < s.length && s[i + 1] == "'") {
        i += 2;
        continue;
      }
      if (i + 1 < s.length && (s[i + 1] == '{' || s[i + 1] == '}')) {
        final int close = s.indexOf("'", i + 1);
        i = close < 0 ? s.length : close + 1;
        continue;
      }
      i++;
      continue;
    }
    if (c == '}') {
      if (nested) return i;
      throw FormatException('A "}" closes nothing.', s, i);
    }
    if (c == '{') {
      i = _parseArgument(s, i + 1, found);
      continue;
    }
    i++;
  }
  if (nested) throw FormatException('A "{" is never closed.', s, start);
  return i;
}

/// Parses an argument after its `{`; answers the index after its `}`.
int _parseArgument(String s, int start, Map<String, String> found) {
  int i = start;
  while (i < s.length && s[i] != ',' && s[i] != '}') {
    if (s[i] == '{') throw FormatException('A "{" inside a name.', s, i);
    i++;
  }
  if (i >= s.length) throw FormatException('A "{" is never closed.', s, start);
  final String name = s.substring(start, i).trim();
  if (name.isEmpty) throw FormatException('A "{}" with no name.', s, start);
  if (s[i] == '}') {
    found.putIfAbsent(name, () => '');
    return i + 1;
  }
  // `{name, type` then `}` or `, branches}`.
  final int typeStart = ++i;
  while (i < s.length && s[i] != ',' && s[i] != '}') {
    i++;
  }
  if (i >= s.length) throw FormatException('A "{" is never closed.', s, start);
  final String type = s.substring(typeStart, i).trim();
  found[name] = type;
  if (s[i] == '}') return i + 1;
  i++;
  if (type == 'plural' || type == 'select' || type == 'selectordinal') {
    while (true) {
      while (i < s.length && s[i] != '{' && s[i] != '}') {
        i++;
      }
      if (i >= s.length) {
        throw FormatException('A "{" is never closed.', s, start);
      }
      if (s[i] == '}') return i + 1;
      final int close = _parseMessage(s, i + 1, found, nested: true);
      i = close + 1;
    }
  }
  // A style (`{n, number, ::currency/EUR}`): skip to the matching brace.
  int depth = 1;
  while (i < s.length) {
    if (s[i] == '{') depth++;
    if (s[i] == '}' && --depth == 0) return i + 1;
    i++;
  }
  throw FormatException('A "{" is never closed.', s, start);
}

/// [message] with its placeholders filled from [args]: a plural argument's
/// branch chosen by [count] under [locale]'s rules (`=N` first, `#` is the
/// count), a select argument's by its value (`other` otherwise). A
/// placeholder with no value stays as written, and a message that does not
/// parse is answered as written: a page never fails to render over a brace.
String dvFormatMessage(
  String message, {
  Map<String, String> args = const <String, String>{},
  num? count,
  String locale = 'en',
}) {
  try {
    dvMessageArguments(message);
  } on FormatException {
    // Not a message ICU can read (an unmatched brace): its plain {name}s are
    // still filled, as they always were.
    String plain = message;
    for (final MapEntry<String, String> arg in args.entries) {
      plain = plain.replaceAll('{${arg.key}}', arg.value);
    }
    return plain;
  }
  return _format(message, args, count, locale, null);
}

String _format(String s, Map<String, String> args, num? count, String locale,
    String? hash) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  while (i < s.length) {
    final String c = s[i];
    if (c == "'") {
      if (i + 1 < s.length && s[i + 1] == "'") {
        out.write("'");
        i += 2;
        continue;
      }
      if (i + 1 < s.length && (s[i + 1] == '{' || s[i + 1] == '}')) {
        final int close = s.indexOf("'", i + 1);
        final int end = close < 0 ? s.length : close;
        out.write(s.substring(i + 1, end));
        i = end + 1;
        continue;
      }
    }
    if (c == '#' && hash != null) {
      out.write(hash);
      i++;
      continue;
    }
    if (c != '{') {
      out.write(c);
      i++;
      continue;
    }
    final int close = _matching(s, i);
    final String inner = s.substring(i + 1, close);
    i = close + 1;
    final int comma = inner.indexOf(',');
    if (comma < 0) {
      final String name = inner.trim();
      out.write(args[name] ?? (name == 'count' && count != null ? '$count' : '{$name}'));
      continue;
    }
    final String name = inner.substring(0, comma).trim();
    final String rest = inner.substring(comma + 1);
    final int second = rest.indexOf(',');
    final String type = (second < 0 ? rest : rest.substring(0, second)).trim();
    final Map<String, String> branches =
        second < 0 ? const <String, String>{} : _branches(rest.substring(second + 1));
    String? chosen;
    String? nextHash = hash;
    if (type == 'plural' || type == 'selectordinal') {
      final num? n = count ?? num.tryParse(args[name] ?? '');
      if (n != null) {
        nextHash = '$n';
        chosen = branches['=$n'] ??
            branches[dvPluralCategory(locale: locale, count: n).name] ??
            branches['other'];
      }
    } else if (type == 'select') {
      chosen = branches[args[name]] ?? branches['other'];
    } else {
      chosen = null;
      out.write(args[name] ?? '{$inner}');
      continue;
    }
    out.write(chosen == null ? '{$inner}' : _format(chosen, args, count, locale, nextHash));
  }
  return out.toString();
}

/// The index of the `}` closing the `{` at [open].
int _matching(String s, int open) {
  int depth = 0;
  for (int i = open; i < s.length; i++) {
    if (s[i] == '{') depth++;
    if (s[i] == '}' && --depth == 0) return i;
  }
  return s.length - 1;
}

/// `one{...} other{...}` as selector to text.
Map<String, String> _branches(String s) {
  final Map<String, String> out = <String, String>{};
  int i = 0;
  while (i < s.length) {
    final int open = s.indexOf('{', i);
    if (open < 0) break;
    final String selector = s.substring(i, open).trim();
    final int close = _matching(s, open);
    out[selector] = s.substring(open + 1, close);
    i = close + 1;
  }
  return out;
}

/// What is wrong with [text] as a translation of [compiled], in plain words,
/// or null when nothing is.
///
/// Every placeholder [compiled] has must be in [text] under the same name
/// and kind, and [text] may have none that [compiled] does not: the code that
/// fills the string in passes exactly the compiled one's.
String? dvMessageProblem({required String compiled, required String text}) {
  final Map<String, String> want;
  try {
    want = dvMessageArguments(compiled);
  } on FormatException {
    // The compiled string is not a well-formed message; only the new text's
    // own shape can be checked.
    try {
      dvMessageArguments(text);
      return null;
    } on FormatException catch (error) {
      return 'The braces do not match: ${error.message}';
    }
  }
  final Map<String, String> have;
  try {
    have = dvMessageArguments(text);
  } on FormatException catch (error) {
    return 'The braces do not match: ${error.message}';
  }
  final List<String> missing = <String>[
    for (final String name in want.keys)
      if (!have.containsKey(name)) '{$name}',
  ];
  final List<String> extra = <String>[
    for (final String name in have.keys)
      if (!want.containsKey(name)) '{$name}',
  ];
  if (missing.isNotEmpty && extra.isNotEmpty) {
    // A rename: name both, or the translator is told to keep a placeholder
    // they think they kept.
    return 'It has ${extra.join(', ')} where the original has '
        '${missing.join(', ')}. Keep the original\'s names: the page fills '
        '${missing.length == 1 ? 'it' : 'them'} in.';
  }
  if (missing.isNotEmpty) {
    return 'It has to keep ${missing.join(', ')}: the page fills '
        '${missing.length == 1 ? 'it' : 'them'} in.';
  }
  if (extra.isNotEmpty) {
    return 'The original has no ${extra.join(', ')}. Use only '
        '${want.isEmpty ? 'plain text' : want.keys.map((String n) => '{$n}').join(', ')}.';
  }
  for (final MapEntry<String, String> argument in want.entries) {
    if (have[argument.key] != argument.value) {
      final String kind = argument.value.isEmpty
          ? 'a plain value'
          : argument.value;
      return '{${argument.key}} is $kind in the original, so it has to be '
          '$kind here too.';
    }
  }
  return null;
}

/// Whether [tag] reads as a language tag: `fr`, `pt-BR`, `zh-Hant-TW`.
bool dvIsLocaleTag(String tag) =>
    RegExp(r'^[A-Za-z]{2,3}([-_][A-Za-z0-9]{2,8})*$').hasMatch(tag);

/// A refused change: [message] says why in words a translator understands.
class DVInterfaceTextRefusal implements Exception {
  const DVInterfaceTextRefusal(this.status, this.code, this.message);

  final int status;
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// One key of one language, as the Translations screen lists it.
class DVInterfaceTextEntry {
  const DVInterfaceTextEntry({
    required this.key,
    required this.original,
    required this.compiled,
    required this.change,
    required this.text,
    required this.placeholders,
  });

  final String key;

  /// The default language's compiled text.
  final String? original;

  /// This language's compiled text, or null where the build has none.
  final String? compiled;

  /// The text stored in Studio for this language, or null.
  final String? change;

  /// What a reader sees.
  final String text;

  /// The placeholders the text has to keep.
  final List<String> placeholders;

  /// Neither compiled nor changed for this language: a reader sees the
  /// default language's text.
  bool get missing =>
      (compiled == null || compiled!.isEmpty) && (change == null);

  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'original': original,
    'compiled': compiled,
    'change': change,
    'text': text,
    'placeholders': placeholders,
    'missing': missing,
  };
}

/// What an ARB import did.
class DVInterfaceTextImport {
  const DVInterfaceTextImport({required this.saved, required this.refused});

  /// How many strings were stored.
  final int saved;

  /// The keys not stored, with why.
  final Map<String, String> refused;

  Map<String, Object?> toJson() => <String, Object?>{
    'saved': saved,
    'refused': refused,
  };
}

/// One language's changes for the client, and its version.
class DVInterfaceTextCatalogue {
  const DVInterfaceTextCatalogue({required this.body, required this.etag});

  final String body;
  final String etag;
}

/// The changed interface text of one application: stored, checked, resolved
/// and served.
class DVInterfaceText {
  DVInterfaceText({
    required DVDatabaseAdapter? Function() database,
    required DVCompiledCatalogues Function() compiled,
    DateTime Function()? clock,
    this.freshFor = const Duration(seconds: 10),
  }) : _database = database,
       _compiledSource = compiled,
       _clock = clock ?? DateTime.now;

  /// The one the running server answers pages with, set by the generated
  /// backend (and `dartvel dev --release`) when Studio is compiled in. Null
  /// is no changes: every page is served as the build captured it.
  static DVInterfaceText? served;

  final DVDatabaseAdapter? Function() _database;
  final DVCompiledCatalogues Function() _compiledSource;
  final DateTime Function() _clock;

  /// How long a read is kept before the database is asked again. A save in
  /// this process clears it at once; another process sharing the database
  /// sees the change within this long.
  final Duration freshFor;

  DVCompiledCatalogues? _compiled;
  DateTime? _compiledAt;
  final Map<String, (DateTime, Map<String, String>)> _overrides =
      <String, (DateTime, Map<String, String>)>{};
  final Map<String, DVInterfaceTextCatalogue> _catalogues =
      <String, DVInterfaceTextCatalogue>{};

  bool _stale(DateTime? at) =>
      at == null || _clock().difference(at) >= freshFor;

  /// The compiled catalogues, read again at most every [freshFor].
  DVCompiledCatalogues get compiled {
    if (_compiled == null || _stale(_compiledAt)) {
      _compiled = _compiledSource();
      _compiledAt = _clock();
    }
    return _compiled!;
  }

  /// The added languages as last read, and when.
  (DateTime, List<String>)? _added;

  void _forget() {
    _added = null;
    _overrides.clear();
    _catalogues.clear();
    _compiled = null;
    // Pages the server keeps were rendered with the old text.
    dvPurgeRenderedPages();
  }

  DVContentWorkflow<DVInterfaceTextChanges>? _workflow;
  DVDatabaseAdapter? _workflowDatabase;
  Future<void>? _schema;

  /// The workflow over the current database, or null without one.
  DVContentWorkflow<DVInterfaceTextChanges>? get _versions {
    final DVDatabaseAdapter? database = _database();
    if (database == null) return null;
    if (!identical(database, _workflowDatabase)) {
      _workflowDatabase = database;
      _schema = null;
      _workflow = DVContentWorkflow<DVInterfaceTextChanges>(
        kind: dvInterfaceTextKind,
        encode: (DVInterfaceTextChanges changes) => changes.toJson(),
        decode: DVInterfaceTextChanges.fromJson,
        documentId: (DVInterfaceTextChanges changes) => changes.locale,
        actorId: (Object? user) => user == null ? 'studio' : '$user',
        database: database,
        authorization: const _DVStudioTextWrites(),
        // Studio's own edits go live on save; review belongs to the
        // application that registers policies for it.
        requireApproval: false,
        clock: () => _clock().toUtc(),
      );
    }
    return _workflow;
  }

  Future<DVContentWorkflow<DVInterfaceTextChanges>?> _ready() async {
    final DVContentWorkflow<DVInterfaceTextChanges>? workflow = _versions;
    if (workflow == null) return null;
    await (_schema ??= workflow.ensureSchema());
    return workflow;
  }

  Future<DVContentWorkflow<DVInterfaceTextChanges>> _writable() async {
    final DVContentWorkflow<DVInterfaceTextChanges>? workflow = await _ready();
    if (workflow == null) {
      throw const DVInterfaceTextRefusal(
        503,
        'no_database',
        'This server has no database to keep changed text in.',
      );
    }
    return workflow;
  }

  /// The changes published for [locale], by key.
  Future<Map<String, String>> overrides(String locale) async {
    final (DateTime, Map<String, String>)? kept = _overrides[locale];
    if (kept != null && !_stale(kept.$1)) return kept.$2;
    Map<String, String> found = const <String, String>{};
    try {
      final DVContentVersion<DVInterfaceTextChanges>? live =
          await (await _ready())?.current(locale);
      if (live != null) found = Map<String, String>.unmodifiable(live.document.texts);
    } on Object {
      // A database that refuses: nothing changed.
    }
    _overrides[locale] = (_clock(), found);
    return found;
  }

  /// Publishes [texts] as [locale]'s changes: a new version of its catalog.
  Future<void> _publish(String locale, Map<String, String> texts) async {
    final DVContentWorkflow<DVInterfaceTextChanges> workflow = await _writable();
    final DVInterfaceTextChanges document =
        DVInterfaceTextChanges(locale: locale, texts: texts);
    DVContentVersion<DVInterfaceTextChanges>? open;
    for (final DVContentVersion<DVInterfaceTextChanges> v
        in await workflow.versions(locale)) {
      if (v.state == DVContentState.review) {
        // Under review elsewhere: Studio's save replaces it.
        await workflow.withdraw(v, as: null);
      } else if (v.state == DVContentState.draft ||
          v.state == DVContentState.approved ||
          v.state == DVContentState.scheduled) {
        open = v;
      }
    }
    final DVContentVersion<DVInterfaceTextChanges> version = open == null
        ? await workflow.draft(document, as: null)
        : await workflow.edit(open, document, as: null);
    await workflow.publish(version, as: null);
    _forget();
  }

  /// The languages added in Studio.
  Future<List<String>> addedLocales() async {
    final (DateTime, List<String>)? kept = _added;
    if (kept != null && !_stale(kept.$1)) return kept.$2;
    final List<String> found = await _readAddedLocales();
    _added = (_clock(), found);
    return found;
  }

  Future<List<String>> _readAddedLocales() async {
    final DVDatabaseAdapter? database = _database();
    if (database == null) return const <String>[];
    try {
      final Object? value = await dvStudioSetting(database, dvInterfaceLocalesSetting);
      return <String>[
        if (value is List)
          for (final Object? l in value) '$l',
      ]..sort();
    } on Object {
      return const <String>[];
    }
  }

  /// Every language: the compiled ones (default first), then the added ones.
  Future<List<String>> locales() async {
    final List<String> built = compiled.locales;
    return <String>[
      ...built,
      for (final String l in await addedLocales())
        if (!built.contains(l)) l,
    ];
  }

  /// Adds [locale], refusing a tag that is not a language tag.
  Future<void> addLocale(String locale) async {
    final String tag = locale.trim().replaceAll('_', '-');
    if (!dvIsLocaleTag(tag)) {
      throw DVInterfaceTextRefusal(
        400,
        'bad_locale',
        '"$locale" is not a language code. Use one like fr, pt-BR or zh-Hant.',
      );
    }
    if ((await locales()).contains(tag)) return;
    final DVDatabaseAdapter? database = _database();
    if (database == null) {
      throw const DVInterfaceTextRefusal(
        503,
        'no_database',
        'This server has no database to keep an added language in.',
      );
    }
    await dvStudioSaveSetting(database, dvInterfaceLocalesSetting, <String>[
      ...await _readAddedLocales(),
      tag,
    ]..sort());
    _forget();
  }

  Future<void> _requireLocale(String locale) async {
    if (!(await locales()).contains(locale)) {
      throw DVInterfaceTextRefusal(
        404,
        'no_locale',
        'This application has no language "$locale". Add it first.',
      );
    }
  }

  /// The compiled text [text] for [key] in [locale] is checked against: this
  /// language's, or the default's.
  String? _reference(String locale, String key) {
    final DVCompiledCatalogues c = compiled;
    final String? own = c.messages[locale]?[key];
    if (own != null && own.isNotEmpty) return own;
    return c.messages[c.defaultLocale]?[key] ??
        <String?>[for (final Map<String, String> m in c.messages.values) m[key]]
            .whereType<String>()
            .firstOrNull;
  }

  /// Stores [text] for [key] in [locale], or refuses it.
  Future<void> save(String locale, String key, String text) async {
    _check(locale, key, text);
    await _requireLocale(locale);
    final Map<String, String> current = await _fresh(locale);
    if (current[key] == text) return;
    await _publish(locale, <String, String>{...current, key: text});
  }

  /// The changes as stored now, not as last read.
  Future<Map<String, String>> _fresh(String locale) {
    _overrides.remove(locale);
    return overrides(locale);
  }

  /// Refuses [text] for [key] in [locale] when it is not something the page
  /// can fill in.
  void _check(String locale, String key, String text) {
    final String? reference = _reference(locale, key);
    if (reference == null) {
      throw DVInterfaceTextRefusal(
        404,
        'no_key',
        'No language of this application has the text "$key".',
      );
    }
    final String? problem = dvMessageProblem(compiled: reference, text: text);
    if (problem != null) {
      throw DVInterfaceTextRefusal(422, 'placeholders', problem);
    }
  }

  /// Removes the change for [key] in [locale]; false when there was none.
  Future<bool> remove(String locale, String key) async {
    await _writable();
    final Map<String, String> current = await _fresh(locale);
    if (!current.containsKey(key)) return false;
    await _publish(locale, <String, String>{...current}..remove(key));
    return true;
  }

  /// What a reader of [locale] sees for [key], or null when no language has it.
  Future<String?> resolve(String locale, String key) async {
    final String? changed = (await overrides(locale))[key];
    if (changed != null) return changed;
    final DVCompiledCatalogues c = compiled;
    final String? own = c.messages[locale]?[key];
    if (own != null && own.isNotEmpty) return own;
    if (locale != c.defaultLocale) {
      final String? fallback = (await overrides(c.defaultLocale))[key];
      if (fallback != null) return fallback;
    }
    final String? original = c.messages[c.defaultLocale]?[key];
    return original == null || original.isEmpty ? null : original;
  }

  /// Every key, as [locale] has it.
  Future<List<DVInterfaceTextEntry>> entries(String locale) async {
    final DVCompiledCatalogues c = compiled;
    final Map<String, String> changes = await overrides(locale);
    final List<String> keys = <String>{...c.keys, ...changes.keys}.toList()
      ..sort();
    return <DVInterfaceTextEntry>[
      for (final String key in keys)
        DVInterfaceTextEntry(
          key: key,
          original: c.messages[c.defaultLocale]?[key],
          compiled: c.messages[locale]?[key],
          change: changes[key],
          text: await resolve(locale, key) ?? key,
          placeholders: _placeholders(_reference(locale, key) ?? ''),
        ),
    ];
  }

  static List<String> _placeholders(String message) {
    try {
      return dvMessageArguments(message).keys.toList();
    } on FormatException {
      return const <String>[];
    }
  }

  /// [locale] as an ARB document: what a reader sees for every key this
  /// language has, and an empty string for every key it is missing.
  Future<String> exportArb(String locale) async {
    await _requireLocale(locale);
    final Map<String, Object?> out = <String, Object?>{'@@locale': locale};
    for (final DVInterfaceTextEntry entry in await entries(locale)) {
      out[entry.key] = entry.missing ? '' : entry.text;
    }
    return '${const JsonEncoder.withIndent('  ').convert(out)}\n';
  }

  /// Stores every translation in the ARB [source] for [locale] that differs
  /// from what is compiled; keys no language has, and text that breaks a
  /// placeholder, are named in the answer and not stored.
  Future<DVInterfaceTextImport> importArb(String locale, String source) async {
    await _requireLocale(locale);
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const DVInterfaceTextRefusal(
        400,
        'bad_arb',
        'That is not an ARB file (it is not JSON).',
      );
    }
    if (decoded is! Map) {
      throw const DVInterfaceTextRefusal(
        400,
        'bad_arb',
        'That is not an ARB file (it is not a JSON object).',
      );
    }
    final Map<String, String> current = await _fresh(locale);
    final Map<String, String> next = <String, String>{...current};
    int saved = 0;
    final Map<String, String> refused = <String, String>{};
    for (final MapEntry<Object?, Object?> entry in decoded.entries) {
      final String key = '${entry.key}';
      if (key.startsWith('@')) continue;
      final Object? value = entry.value;
      if (value is! String || value.isEmpty) continue;
      if (current[key] == value) continue;
      if (current[key] == null && compiled.messages[locale]?[key] == value) {
        continue;
      }
      try {
        _check(locale, key, value);
        next[key] = value;
        saved++;
      } on DVInterfaceTextRefusal catch (refusal) {
        refused[key] = refusal.message;
      }
    }
    // One version for the whole file, so it rolls back as one.
    if (saved > 0) await _publish(locale, next);
    return DVInterfaceTextImport(saved: saved, refused: refused);
  }

  /// What the client applies for [locale]: every key a change decides, with
  /// the text a reader sees. Kept until the next save in this process.
  Future<DVInterfaceTextCatalogue> clientCatalogue(String locale) async {
    final DVInterfaceTextCatalogue? kept = _catalogues[locale];
    // Kept while this language's changes are fresh: another process sharing
    // the database is heard from within [freshFor].
    final (DateTime, Map<String, String>)? read = _overrides[locale];
    if (kept != null && read != null && !_stale(read.$1)) return kept;
    final DVCompiledCatalogues c = compiled;
    final Map<String, String> own = await overrides(locale);
    final Map<String, String> fallback = locale == c.defaultLocale
        ? const <String, String>{}
        : await overrides(c.defaultLocale);
    final Map<String, String> messages = <String, String>{...own};
    for (final MapEntry<String, String> e in fallback.entries) {
      final String? compiledHere = c.messages[locale]?[e.key];
      if (!messages.containsKey(e.key) &&
          (compiledHere == null || compiledHere.isEmpty)) {
        messages[e.key] = e.value;
      }
    }
    final List<String> keys = messages.keys.toList()..sort();
    final Map<String, String> sorted = <String, String>{
      for (final String k in keys) k: messages[k]!,
    };
    final String version = sha256
        .convert(utf8.encode(jsonEncode(<Object?>[locale, sorted])))
        .toString()
        .substring(0, 16);
    final DVInterfaceTextCatalogue catalogue = DVInterfaceTextCatalogue(
      body: jsonEncode(<String, Object?>{
        'locale': locale,
        'version': version,
        'messages': sorted,
      }),
      etag: '"$version"',
    );
    return _catalogues[locale] = catalogue;
  }

  /// Answers `GET /_dartvel/i18n/<locale>.json`, or null for any other path.
  ///
  /// Public: the text is what every page shows anybody. `no-cache` with an
  /// ETag, so a browser keeps one copy and asks only whether it changed.
  Future<Response?> respond(Request request) async {
    final String path = request.url.path;
    if (!path.startsWith('$dvInterfaceTextPath/') || !path.endsWith('.json')) {
      return null;
    }
    final String method = request.method.toUpperCase();
    if (method != 'GET' && method != 'HEAD') return null;
    final String locale = Uri.decodeComponent(
      path.substring(
        dvInterfaceTextPath.length + 1,
        path.length - '.json'.length,
      ),
    );
    if (!dvIsLocaleTag(locale) || !(await locales()).contains(locale)) {
      return Response(
        404,
        headers: Headers(const <String, String>{
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        }),
        body: Stream<List<int>>.value(
          utf8.encode('{"error":"no_locale","messages":{}}'),
        ),
      );
    }
    final DVInterfaceTextCatalogue catalogue = await clientCatalogue(locale);
    final Map<String, String> headers = <String, String>{
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-cache',
      'etag': catalogue.etag,
    };
    if (request.headers.get('if-none-match') == catalogue.etag) {
      return Response(
        304,
        headers: Headers(headers),
        body: const Stream<List<int>>.empty(),
      );
    }
    return Response(
      200,
      headers: Headers(headers),
      body: method == 'HEAD'
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(catalogue.body)),
    );
  }

  /// The language a page is written in: its `<html lang>`, matched to one
  /// of the application's, else the default.
  String _pageLocale(String html, List<String> known, String fallback) {
    final String? lang = RegExp(
      r'''<html\b[^>]*\blang=["']?([A-Za-z0-9_-]+)''',
      caseSensitive: false,
    ).firstMatch(html)?.group(1);
    if (lang == null) return fallback;
    final String tag = lang.replaceAll('_', '-').toLowerCase();
    for (final String l in known) {
      if (l.toLowerCase() == tag) return l;
    }
    for (final String l in known) {
      if (l.toLowerCase().split('-').first == tag.split('-').first) return l;
    }
    return fallback;
  }

  /// [html] as the build captured it, with the changed text of its language
  /// in place, and the changes written in for the client. Unchanged when the
  /// language has no changes.
  ///
  /// Only a whole text node, or a whole `title`/`aria-label`/`alt`/
  /// `placeholder` value, that is exactly a compiled string (its
  /// placeholders filled with anything) is replaced; scripts, styles and
  /// text that merely contains the string are left alone.
  Future<String> translatePage(String html) async {
    final DVCompiledCatalogues c = compiled;
    if (c.messages.isEmpty) return html;
    final String locale = _pageLocale(html, await locales(), c.defaultLocale);
    final DVInterfaceTextCatalogue catalogue = await clientCatalogue(locale);
    final Map<String, Object?> body = (jsonDecode(catalogue.body) as Map)
        .cast<String, Object?>();
    final Map<String, Object?> messages = (body['messages']! as Map)
        .cast<String, Object?>();
    if (messages.isEmpty) return html;

    final List<_Replacement> replacements = <_Replacement>[
      for (final MapEntry<String, Object?> e in messages.entries)
        if ((c.messages[locale]?[e.key] ?? c.messages[c.defaultLocale]?[e.key])
            case final String from when from.isNotEmpty && from != e.value)
          _Replacement(from, '${e.value}'),
    ];
    String replace(String raw) {
      final String decoded = _unescape(raw);
      final String trimmed = decoded.trim();
      if (trimmed.isEmpty) return raw;
      for (final _Replacement r in replacements) {
        final String? out = r.apply(trimmed);
        if (out == null) continue;
        final int lead = decoded.indexOf(trimmed);
        return _escape(decoded.substring(0, lead)) +
            _escape(out) +
            _escape(decoded.substring(lead + trimmed.length));
      }
      return raw;
    }

    final RegExp token = RegExp(
      r'(<script\b[\s\S]*?</script\s*>|<style\b[\s\S]*?</style\s*>|<!--[\s\S]*?-->|<[^>]*>)|([^<]+)',
      caseSensitive: false,
    );
    final RegExp label = RegExp(
      r'''(\s(?:aria-label|title|alt|placeholder)=)"([^"]*)"''',
    );
    final StringBuffer out = StringBuffer();
    for (final RegExpMatch m in token.allMatches(html)) {
      final String? tag = m.group(1);
      if (tag != null) {
        final String lower = tag.toLowerCase();
        out.write(
          lower.startsWith('<script') ||
                  lower.startsWith('<style') ||
                  lower.startsWith('<!--')
              ? tag
              : tag.replaceAllMapped(
                  label,
                  (Match a) => '${a.group(1)}"${replace(a.group(2)!)}"',
                ),
        );
      } else {
        out.write(replace(m.group(2)!));
      }
    }
    final String translated = out.toString();
    // `<` escaped so the block can never close its own script element.
    final String block =
        '<script type="application/json" '
        'id="$dvInterfaceTextElementId">'
        '${catalogue.body.replaceAll('<', r'<')}</script>';
    final int at = dvBodyEndInsertionPoint(translated);
    return at < 0
        ? '$translated$block'
        : '${translated.substring(0, at)}$block${translated.substring(at)}';
  }
}

/// A compiled string and the text that replaces it, with the compiled
/// string's placeholders matched to anything and carried across.
class _Replacement {
  _Replacement(this.from, this.to)
    : _pattern = _patternFor(from),
      _names = _namesIn(from);

  final String from;
  final String to;
  final RegExp? _pattern;
  final List<String> _names;

  static List<String> _namesIn(String s) => <String>[
    for (final RegExpMatch m in RegExp(r'\{(\w+)\}').allMatches(s)) m.group(1)!,
  ];

  static RegExp? _patternFor(String s) {
    if (!RegExp(r'\{\w+\}').hasMatch(s)) return null;
    // Plural and select messages are rendered by code: no literal to match.
    if (RegExp(r'\{\s*\w+\s*,').hasMatch(s)) return null;
    final StringBuffer pattern = StringBuffer('^');
    int last = 0;
    for (final RegExpMatch m in RegExp(r'\{(\w+)\}').allMatches(s)) {
      pattern
        ..write(RegExp.escape(s.substring(last, m.start)))
        ..write('(.+?)');
      last = m.end;
    }
    pattern
      ..write(RegExp.escape(s.substring(last)))
      ..write(r'$');
    return RegExp(pattern.toString(), dotAll: true);
  }

  String? apply(String text) {
    final RegExp? pattern = _pattern;
    if (pattern == null) return text == from ? to : null;
    final RegExpMatch? m = pattern.firstMatch(text);
    if (m == null) return null;
    final Map<String, String> values = <String, String>{
      for (int i = 0; i < _names.length; i++) _names[i]: m.group(i + 1)!,
    };
    return to.replaceAllMapped(
      RegExp(r'\{(\w+)\}'),
      (Match a) => values[a.group(1)] ?? a.group(0)!,
    );
  }
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&');

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
