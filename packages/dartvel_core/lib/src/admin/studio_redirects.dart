/// Redirects kept in the application's database and edited in Studio,
/// layered over the ones `dartvel.redirects` compiled into the build.
///
/// `dartvel.redirects` in `pubspec.yaml` is code: changing one means a
/// rebuild and a deploy. A site that renames a page, retires a product or
/// prints a short link on a flyer needs the redirect now, from the person
/// who manages the site. These are those: a table in the application's own
/// database, read by the running web server through a small cache that a
/// Studio write clears, so a redirect saved in Studio answers the next
/// request with no build.
///
/// One rule decides which wins. When a stored redirect and a compiled one
/// name the same address, **the stored one wins**: it is the newer decision,
/// made by the person running the site, and the project's settings are what
/// it is layered over. Studio shows the compiled ones read-only, marked as
/// coming from the project's settings, with the ones a stored redirect
/// replaces said so.
///
/// Nothing is read from the database per request. The redirects are read
/// once and kept for [DVStoredRedirects.refreshEvery] (another process's
/// write is seen within that), and a write through Studio in this process
/// clears them at once. Visits are counted in memory and written in one
/// batch per redirect every [DVStoredRedirects.flushEvery], never one write
/// per visit.
library;

import 'dart:async';
import 'dart:convert';

import '../database/adapter.dart';
import '../database/records.dart';
import '../web/asset_source.dart';
import '../web/page_data.dart' show DVConfiguredRedirect, dvConfiguredRedirect, dvRedirectKinds;

/// The collection stored redirects are kept in.
const String dvStudioRedirectsTable = 'dartvel_redirects';

/// A stored redirect as a record, keyed by the address it answers.
const DVRecordShape dvStudioRedirectsShape = DVRecordShape(
  collection: dvStudioRedirectsTable,
  key: 'from',
  fields: <String, DVFieldType>{
    'from': DVFieldType.text,
    'to': DVFieldType.text,
    'status': DVFieldType.integer,
    'note': DVFieldType.text,
    'hits': DVFieldType.integer,
    'lastHitAt': DVFieldType.text,
    'createdBy': DVFieldType.text,
    'createdAt': DVFieldType.text,
    'updatedAt': DVFieldType.text,
  },
);

/// The statuses a stored redirect may answer with are [dvRedirectKinds].

/// A stored redirect from a record of [dvStudioRedirectsShape]: read by
/// [dvConfiguredRedirect], as the build's are.
DVConfiguredRedirect dvRedirectFromRecord(Map<String, Object?> row) {
  final String from = '${row['from']}';
  return dvConfiguredRedirect(<String, Object?>{
        from: <String, Object?>{...row, 'source': 'studio'},
      }, from) ??
      DVConfiguredRedirect.stored(from: from, to: '', status: 301);
}

/// [redirect] as a record of [dvStudioRedirectsShape].
Map<String, Object?> dvRedirectRecord(DVConfiguredRedirect redirect) => <String, Object?>{
      'from': redirect.from,
      'to': redirect.to,
      'status': redirect.status,
      'note': redirect.note,
      'hits': redirect.hits,
      'lastHitAt': redirect.lastHitAt,
      'createdBy': redirect.createdBy,
      'createdAt': redirect.createdAt,
      'updatedAt': redirect.updatedAt,
    };

/// The manifest's `redirects` with the stored ones laid over it, in the
/// manifest's own shape: the one map the server matches a request against
/// with [dvConfiguredRedirect]. A stored redirect replaces a compiled one for
/// the same address.
Map<String, Object?> dvRedirectsWithStored(
  Object? compiled,
  Map<String, DVConfiguredRedirect> stored,
) =>
    <String, Object?>{
      if (compiled is Map)
        for (final MapEntry<Object?, Object?> entry in compiled.entries)
          if (!stored.containsKey('${entry.key}')) '${entry.key}': entry.value,
      for (final DVConfiguredRedirect redirect in stored.values) redirect.from: redirect.toJson(),
    };

Map<String, Object?> _entries(Map<String, DVConfiguredRedirect> redirects) => <String, Object?>{
      for (final DVConfiguredRedirect redirect in redirects.values) redirect.from: redirect.toJson(),
    };
/// One step of a trace: the address, where it went, and whose rule it was.
typedef DVRedirectHop = ({String from, String to, int status, bool stored});

/// Where an address ends up, followed through every redirect.
final class DVRedirectTrace {
  const DVRedirectTrace({
    required this.start,
    required this.hops,
    required this.end,
    this.loop = false,
    this.gone = false,
    this.leavesSite = false,
  });

  /// The address asked about.
  final String start;

  /// Each redirect followed, in order.
  final List<DVRedirectHop> hops;

  /// Where the visitor ends up: an address of this site, or an outside URL.
  final String end;

  /// Whether the redirects lead back to an address already passed.
  final bool loop;

  /// Whether the last address is answered as gone.
  final bool gone;

  /// Whether the end is on another site.
  final bool leavesSite;

  /// The trace in words, for Studio: `/a → /b → /c`.
  String get path => <String>[start, for (final DVRedirectHop hop in hops) hop.to].join(' → ');

  Map<String, Object?> toJson() => <String, Object?>{
        'start': start,
        'end': end,
        'hops': <Object?>[
          for (final DVRedirectHop hop in hops)
            <String, Object?>{
              'from': hop.from,
              'to': hop.to,
              'status': hop.status,
              'source': hop.stored ? 'studio' : 'settings',
            },
        ],
        'loop': loop,
        'gone': gone,
        'leavesSite': leavesSite,
        'path': path,
      };
}

/// The path part of [to] when it is an address of this site, or null for an
/// outside URL.
String? _sitePath(String to) {
  if (!to.startsWith('/') || to.startsWith('//')) return null;
  final int cut = to.indexOf(RegExp('[?#]'));
  return cut < 0 ? to : to.substring(0, cut);
}

/// Where [start] ends up through [redirects] -- a `redirects` map, stored
/// ones laid over compiled ones by [dvRedirectsWithStored] -- matched hop by
/// hop with [dvConfiguredRedirect], as the server answers each one. Stops at
/// a loop and after [maxHops].
DVRedirectTrace dvTraceRedirect(String start, {Object? redirects, int maxHops = 20}) {
  final List<DVRedirectHop> hops = <DVRedirectHop>[];
  final Set<String> seen = <String>{start};
  String at = start;
  while (hops.length < maxHops) {
    final DVConfiguredRedirect? redirect = dvConfiguredRedirect(redirects, at);
    if (redirect == null) break;
    if (redirect.gone) {
      return DVRedirectTrace(start: start, hops: hops, end: at, gone: true);
    }
    hops.add((from: at, to: redirect.to, status: redirect.status, stored: redirect.stored));
    final String? next = _sitePath(redirect.to);
    if (next == null) {
      return DVRedirectTrace(start: start, hops: hops, end: redirect.to, leavesSite: true);
    }
    if (!seen.add(next)) {
      return DVRedirectTrace(start: start, hops: hops, end: next, loop: true);
    }
    at = next;
  }
  return DVRedirectTrace(start: start, hops: hops, end: at, loop: hops.length >= maxHops);
}

/// Why a redirect may not be saved, in words for the person saving it.
final class DVRedirectRefusal implements Exception {
  const DVRedirectRefusal(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// A redirect checked for saving: the one to store, and what the person
/// saving it should know.
typedef DVCheckedRedirect = ({DVConfiguredRedirect redirect, List<String> warnings});

/// [candidate] checked against what is already stored and compiled, or a
/// [DVRedirectRefusal] saying why it cannot be saved.
///
/// Refused: an address that is not a path of this site, one under Studio's
/// own [mount], the application's API ([apiBase]) or the framework's
/// `/_dartvel`; a kind outside [dvRedirectKinds]; a new address that is not
/// a path or an http(s) URL; and any redirect whose new address leads back
/// to its old one, through stored and compiled redirects alike. Warned: a
/// chain, where the visitor would be sent more than once.
///
/// [stored] is what is stored now, without the redirect being replaced.
DVCheckedRedirect dvCheckRedirect(
  DVConfiguredRedirect candidate, {
  Map<String, DVConfiguredRedirect> stored = const <String, DVConfiguredRedirect>{},
  Map<String, DVConfiguredRedirect> compiled = const <String, DVConfiguredRedirect>{},
  String? mount,
  String apiBase = '/api',
}) {
  final String from = candidate.from.trim();
  final String to = candidate.to.trim();
  if (!from.startsWith('/') || from.startsWith('//')) {
    throw const DVRedirectRefusal(
        'bad_from', 'The old address has to be a path of this site, starting with "/".');
  }
  if (from.contains(RegExp(r'[\s?#]'))) {
    throw const DVRedirectRefusal('bad_from',
        'The old address is a path only: no spaces, and no "?" or "#" part.');
  }
  if (from.length > 2000) {
    throw const DVRedirectRefusal('bad_from', 'The old address is too long.');
  }
  bool under(String prefix) {
    final String bare = prefix.replaceAll(RegExp(r'/+$'), '');
    return bare.isNotEmpty && (from == bare || from.startsWith('$bare/'));
  }

  if (mount != null && under(mount)) {
    throw const DVRedirectRefusal(
        'reserved', "Studio's own addresses cannot be redirected.");
  }
  if (under(apiBase) || under('/_dartvel')) {
    throw const DVRedirectRefusal('reserved',
        "The application's API addresses cannot be redirected.");
  }
  if (!dvRedirectKinds.containsKey(candidate.status)) {
    throw DVRedirectRefusal('bad_status',
        'Choose one of: ${dvRedirectKinds.values.join(', ')}.');
  }
  final bool gone = candidate.status == 410;
  if (!gone) {
    if (to.isEmpty) {
      throw const DVRedirectRefusal('bad_to', 'Say where the old address now goes.');
    }
    final bool path = to.startsWith('/') && !to.startsWith('//');
    final Uri? url = path ? null : Uri.tryParse(to);
    final bool web = url != null && (url.scheme == 'https' || url.scheme == 'http') && url.host.isNotEmpty;
    if (!path && !web) {
      throw const DVRedirectRefusal('bad_to',
          'The new address has to be a path of this site ("/new-page") or a '
          'full web address ("https://example.com/page").');
    }
    if (to.contains(RegExp(r'\s'))) {
      throw const DVRedirectRefusal('bad_to', 'The new address cannot contain spaces.');
    }
  }
  final DVConfiguredRedirect checked = DVConfiguredRedirect.stored(
    from: from,
    to: gone ? '' : to,
    status: candidate.status,
    note: candidate.note == null || candidate.note!.trim().isEmpty ? null : candidate.note!.trim(),
    hits: candidate.hits,
    lastHitAt: candidate.lastHitAt,
    createdBy: candidate.createdBy,
    createdAt: candidate.createdAt,
    updatedAt: candidate.updatedAt,
  );
  final Map<String, DVConfiguredRedirect> after = <String, DVConfiguredRedirect>{
    ...stored,
    from: checked,
  };
  final DVRedirectTrace trace = dvTraceRedirect(from, redirects: dvRedirectsWithStored(_entries(compiled), after));
  if (trace.loop) {
    throw DVRedirectRefusal('loop',
        'This would send visitors round in a circle: ${trace.path}. Change '
        'the new address so it does not lead back to $from.');
  }
  final List<String> warnings = <String>[
    if (trace.hops.length > 1)
      'Visitors are sent ${trace.hops.length} times: ${trace.path}. Point '
          '$from straight at ${trace.end} to save them the extra hop.',
    for (final DVConfiguredRedirect other in stored.values)
      if (other.from != from && !other.gone && _sitePath(other.to) == from)
        'The redirect from ${other.from} leads here, so its visitors are now '
            'sent twice. Point it at ${trace.end} instead.',
    for (final DVConfiguredRedirect other in compiled.values)
      if (other.from != from && !after.containsKey(other.from) && _sitePath(other.to) == from)
        "The project's settings send ${other.from} here, so its visitors are "
            'now sent twice.',
    if (compiled.containsKey(from))
      "This replaces the project's settings for $from, which send it to "
          '${compiled[from]!.to}.',
  ];
  return (redirect: checked, warnings: warnings);
}

/// The stored redirects as the running server answers them: read through a
/// cache, with visits counted in batches.
///
/// One per process, [current]. The generated backend [install]s it over the
/// application's database when Studio is part of the build; until then it
/// has no database and answers nothing, so a build without Studio pays
/// nothing for it.
final class DVStoredRedirects {
  DVStoredRedirects({
    DVDatabaseAdapter? Function()? database,
    this.refreshEvery = const Duration(seconds: 30),
    this.flushEvery = const Duration(seconds: 30),
    DateTime Function()? clock,
  })  : _database = database ?? (() => null),
        _clock = clock ?? DateTime.now;

  /// The one the web server reads and Studio's writes clear.
  static DVStoredRedirects current = DVStoredRedirects();

  /// Makes [current] read from [database].
  static void install(DVDatabaseAdapter? Function() database) {
    current = DVStoredRedirects(database: database);
  }

  final DVDatabaseAdapter? Function() _database;
  final DateTime Function() _clock;

  /// How long the redirects read are trusted before being read again, which
  /// is how long another process's write takes to be answered here.
  final Duration refreshEvery;

  /// How long visits are counted in memory before they are written.
  final Duration flushEvery;

  Map<String, DVConfiguredRedirect>? _kept;
  DateTime? _readAt;
  Future<Map<String, DVConfiguredRedirect>>? _reading;
  int _generation = 0;

  /// How many times the database has been read, for tests and metrics.
  int get reads => _reads;
  int _reads = 0;

  final Map<String, int> _pending = <String, int>{};
  final Map<String, DateTime> _lastHit = <String, DateTime>{};
  Timer? _flushTimer;

  /// The database this reads, or null.
  DVDatabaseAdapter? get database => _database();

  /// Every stored redirect, by address: the kept copy while it is fresh.
  Future<Map<String, DVConfiguredRedirect>> all() {
    final Map<String, DVConfiguredRedirect>? kept = _kept;
    final DateTime? readAt = _readAt;
    if (kept != null && readAt != null && _clock().difference(readAt) < refreshEvery) {
      return Future<Map<String, DVConfiguredRedirect>>.value(kept);
    }
    return _reading ??= _read().whenComplete(() => _reading = null);
  }

  Future<Map<String, DVConfiguredRedirect>> _read() async {
    final int generation = _generation;
    final Map<String, DVConfiguredRedirect> read = await readAll(_database());
    _reads++;
    // A write while this read was out leaves it stale: keep it for this
    // caller, never for the next.
    if (generation == _generation) {
      _kept = read;
      _readAt = _clock();
    }
    return read;
  }

  /// Every redirect stored in [database], read now. An empty map with no
  /// database, or no table yet.
  static Future<Map<String, DVConfiguredRedirect>> readAll(DVDatabaseAdapter? database) async {
    if (database == null) return const <String, DVConfiguredRedirect>{};
    try {
      final List<Map<String, Object?>> rows =
          await DVRecordAdapter.over(database).find(dvStudioRedirectsTable);
      return <String, DVConfiguredRedirect>{
        for (final Map<String, Object?> row in rows)
          '${row['from']}': dvRedirectFromRecord(row),
      };
    } on Object {
      // No table: nothing has been stored.
      return const <String, DVConfiguredRedirect>{};
    }
  }

  /// The stored redirect for [rawPath], or null.
  Future<DVConfiguredRedirect?> match(String rawPath) async => (await all())[rawPath];

  /// [compiled] -- the manifest's `redirects` -- with the stored redirects
  /// laid over it: the one map a request is matched against with
  /// [dvConfiguredRedirect]. [compiled] itself when nothing is stored, and
  /// the same map again until the stored ones or [compiled] change, so a
  /// request pays for no merge.
  Future<Object?> over(Object? compiled) async {
    final Map<String, DVConfiguredRedirect> stored = await all();
    if (stored.isEmpty) return compiled;
    final Map<String, Object?>? layered = _layered;
    if (layered != null && identical(_layeredStored, stored) && identical(_layeredCompiled, compiled)) {
      return layered;
    }
    _layeredStored = stored;
    _layeredCompiled = compiled;
    return _layered = dvRedirectsWithStored(compiled, stored);
  }

  Map<String, Object?>? _layered;
  Map<String, DVConfiguredRedirect>? _layeredStored;
  Object? _layeredCompiled;

  /// Forgets the kept redirects, so the next request reads them again. Every
  /// Studio write calls this.
  void invalidate() {
    _generation++;
    _kept = null;
    _readAt = null;
  }

  /// Counts one visit answered by the redirect from [from]. Kept in memory
  /// and written with the others every [flushEvery].
  void countHit(String from) {
    _pending[from] = (_pending[from] ?? 0) + 1;
    _lastHit[from] = _clock().toUtc();
    _flushTimer ??= Timer(flushEvery, () => unawaited(flushHits()));
  }

  /// Visits counted and not yet written, by address.
  Map<String, int> get pendingHits => Map<String, int>.unmodifiable(_pending);

  /// Writes the visits counted so far: one write per redirect visited, not
  /// per visit. Visits for a redirect that is no longer stored are dropped.
  Future<void> flushHits() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_pending.isEmpty) return;
    final Map<String, int> counts = Map<String, int>.of(_pending);
    final Map<String, DateTime> last = Map<String, DateTime>.of(_lastHit);
    _pending.clear();
    _lastHit.clear();
    final DVDatabaseAdapter? database = _database();
    if (database == null) return;
    final DVRecordAdapter records = DVRecordAdapter.over(database);
    try {
      await records.ensure(dvStudioRedirectsShape);
      for (final MapEntry<String, int> count in counts.entries) {
        final List<Map<String, Object?>> rows = await records.find(
          dvStudioRedirectsTable,
          where: DVFilter.equals('from', count.key),
          fields: const <String>['hits'],
        );
        if (rows.isEmpty) continue;
        final Object? hits = rows.first['hits'];
        await records.update(
          dvStudioRedirectsTable,
          <String, Object?>{
            'hits': (hits is num ? hits.toInt() : int.tryParse('${hits ?? ''}') ?? 0) + count.value,
            'lastHitAt': last[count.key]?.toIso8601String(),
          },
          where: DVFilter.equals('from', count.key),
        );
      }
    } on Object {
      // Counting visits is never a reason for a request to fail; the
      // counts of this batch are lost rather than retried forever.
    }
  }
}

/// [redirects] as CSV: a header and one line per redirect.
String dvRedirectsCsv(Iterable<DVConfiguredRedirect> redirects) {
  String cell(String? value) {
    final String text = value ?? '';
    return text.contains(RegExp('[",\r\n]')) ? '"${text.replaceAll('"', '""')}"' : text;
  }

  final StringBuffer out = StringBuffer('from,to,status,note\r\n');
  for (final DVConfiguredRedirect r in redirects) {
    out.write('${cell(r.from)},${cell(r.to)},${r.status},${cell(r.note)}\r\n');
  }
  return out.toString();
}


/// What Studio's Redirects screen lists: the stored redirects, by
/// address, and the ones from the project's settings, each
/// marked `replaced` when a stored one names the same address.
Map<String, Object?> dvStudioRedirectsList(
  Map<String, DVConfiguredRedirect> stored,
  Map<String, DVConfiguredRedirect> compiled,
) {
  final List<DVConfiguredRedirect> sorted = stored.values.toList()
    ..sort((DVConfiguredRedirect a, DVConfiguredRedirect b) => a.from.compareTo(b.from));
  final List<DVConfiguredRedirect> settings = compiled.values.toList()
    ..sort((DVConfiguredRedirect a, DVConfiguredRedirect b) => a.from.compareTo(b.from));
  return <String, Object?>{
    'redirects': <Object?>[for (final DVConfiguredRedirect r in sorted) dvRedirectJson(r)],
    'fromSettings': <Object?>[
      for (final DVConfiguredRedirect r in settings)
        <String, Object?>{
          'from': r.from,
          'to': r.to,
          'status': r.status,
          'kind': r.kind,
          'replaced': stored.containsKey(r.from),
        },
    ],
  };
}

/// The `redirects` the build wrote into the manifest beside the shell in
/// [webRoot], or null with no web root or no manifest.
Object? dvCompiledRedirectsIn(String? webRoot) {
  if (webRoot == null) return null;
  try {
    final DVAssetFile? file = DVAssetSources.at(webRoot).file('dartvel_routes.json');
    if (file == null) return null;
    final Object? manifest = jsonDecode(utf8.decode(file.bytes()));
    return manifest is Map ? manifest['redirects'] : null;
  } on Object {
    return null;
  }
}

/// [redirect] for Studio's API: its address, kind in words, and the details
/// Studio keeps.
Map<String, Object?> dvRedirectJson(DVConfiguredRedirect redirect) => <String, Object?>{
      'from': redirect.from,
      'to': redirect.to,
      'status': redirect.status,
      'kind': redirect.kind,
      'note': ?redirect.note,
      'hits': redirect.hits,
      'lastHitAt': ?redirect.lastHitAt,
      'createdBy': ?redirect.createdBy,
      'createdAt': ?redirect.createdAt,
      'updatedAt': ?redirect.updatedAt,
    };
