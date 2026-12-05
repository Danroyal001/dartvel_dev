/// Where interactions are kept on the application's server, and the route
/// clients send them to.
///
/// Kept small on purpose, because a site's visits arrive whether anybody
/// reads them or not (see "no per-request logging at volume"): each event is
/// added to a daily count for its day, kind, route, element, destination and
/// referrer, and only a capped sample of raw events is kept beside them.
/// Distinct counts per day are capped too, so a client inventing a new route
/// per request folds into one row instead of growing the table. Counts are
/// kept for `retentionDays` (395 by default, a year and a month to compare
/// with), the raw sample for at most 30 days.
///
/// Through the storage-neutral record operations, so the same counts sit in
/// SQLite, PostgreSQL or a document database.
library dartvel_core.analytics.interactions_store;

import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' show sha256;

import '../database/records.dart';
import '../http/client_address.dart' show DVClientAddress;
import 'interactions.dart';

/// The daily counts and the raw sample, and the report the owner reads.
class DVInteractionStore {
  DVInteractionStore({
    required DVRecordAdapter records,
    this.retentionDays = 395,
    this.sampleCap = 500,
    this.maxRowsPerDay = 5000,
    DateTime Function()? clock,
  })  : _records = records,
        _clock = clock ?? DateTime.now;

  /// The daily counts.
  static const String dailyCollection = 'dartvel_interaction_daily';

  /// The capped raw sample.
  static const String sampleCollection = 'dartvel_interaction_sample';

  /// The route a count past [maxRowsPerDay] is folded into.
  static const String overflowRoute = '(other)';

  static const DVRecordShape _daily = DVRecordShape(
    collection: dailyCollection,
    key: 'id',
    fields: <String, DVFieldType>{
      'id': DVFieldType.text,
      'day': DVFieldType.text,
      'kind': DVFieldType.text,
      'route': DVFieldType.text,
      'name': DVFieldType.text,
      'element': DVFieldType.text,
      'destination': DVFieldType.text,
      'outbound': DVFieldType.text,
      'entry': DVFieldType.integer,
      'referrer': DVFieldType.text,
      'source': DVFieldType.text,
      'medium': DVFieldType.text,
      'campaign': DVFieldType.text,
      'count': DVFieldType.integer,
    },
    indexes: <DVRecordIndex>[
      DVRecordIndex(<String>['day']),
    ],
  );

  static const DVRecordShape _sample = DVRecordShape(
    collection: sampleCollection,
    key: 'id',
    fields: <String, DVFieldType>{
      'id': DVFieldType.text,
      'day': DVFieldType.text,
      'at': DVFieldType.text,
      'event': DVFieldType.text,
    },
    indexes: <DVRecordIndex>[
      DVRecordIndex(<String>['day']),
    ],
  );

  final DVRecordAdapter _records;
  final DateTime Function() _clock;

  /// Days the daily counts are kept.
  final int retentionDays;

  /// Raw events kept per day.
  final int sampleCap;

  /// Distinct counts kept per day; past it new ones fold into one row.
  final int maxRowsPerDay;

  bool _ensured = false;
  Future<void> _chain = Future<void>.value();
  final Map<String, int> _rowsOn = <String, int>{};
  final Map<String, int> _sampledOn = <String, int>{};
  DateTime? _sweptAt;
  int _sampleSeq = 0;

  Future<void> ensure() async {
    if (_ensured) return;
    await _records.ensure(_daily);
    await _records.ensure(_sample);
    _ensured = true;
  }

  static String _day(DateTime at) => at.toUtc().toIso8601String().substring(0, 10);

  /// A short, stable key for one count's fields: the first 16 hex digits
  /// of their SHA-256.
  static String _hash(String text) =>
      sha256.convert(utf8.encode(text)).toString().substring(0, 16);

  Map<String, Object?> _fields(DVInteraction i) => <String, Object?>{
        'kind': i.kind.wire,
        'route': i.route,
        'name': i.name,
        'element': i.element,
        'destination': i.destination,
        'outbound': i.outbound,
        'entry': i.entry ? 1 : 0,
        'referrer': i.referrer,
        'source': i.source,
        'medium': i.medium,
        'campaign': i.campaign,
      };

  /// Adds [events] to today's counts, and to the sample while it has room.
  /// Answers how many were counted. One ingest at a time per process, so
  /// two batches do not both insert the same new count.
  Future<int> ingest(List<DVInteraction> events) {
    final Future<int> result = _chain.then((_) => _ingest(events));
    _chain = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<int> _ingest(List<DVInteraction> events) async {
    if (events.isEmpty) return 0;
    await ensure();
    final DateTime now = _clock();
    final String day = _day(now);
    await _maybeSweep(now);

    // Grouped first: ten views of one page in a batch are one write.
    final Map<String, (Map<String, Object?>, int)> grouped =
        <String, (Map<String, Object?>, int)>{};
    for (final DVInteraction i in events) {
      final Map<String, Object?> fields = _fields(i);
      final String key = _hash(jsonEncode(fields));
      final (Map<String, Object?>, int)? seen = grouped[key];
      grouped[key] = (fields, (seen?.$2 ?? 0) + 1);
    }

    int rows = _rowsOn[day] ??= await _records.count(dailyCollection,
        where: DVFilter.equals('day', day));
    for (final MapEntry<String, (Map<String, Object?>, int)> entry
        in grouped.entries) {
      Map<String, Object?> fields = entry.value.$1;
      String id = '$day-${entry.key}';
      final int add = entry.value.$2;
      List<Map<String, Object?>> existing = await _records.find(dailyCollection,
          where: DVFilter.equals('id', id), limit: 1);
      if (existing.isEmpty && rows >= maxRowsPerDay) {
        // Folded: the kind is kept so totals stay right, the rest is not.
        fields = <String, Object?>{
          ..._fields(DVInteraction(
              kind: DVInteractionKind.fromWire(fields['kind'])!,
              route: overflowRoute)),
          'entry': fields['entry'],
        };
        id = '$day-${_hash(jsonEncode(fields))}';
        existing = await _records.find(dailyCollection,
            where: DVFilter.equals('id', id), limit: 1);
      }
      if (existing.isEmpty) {
        await _records.insert(dailyCollection,
            <String, Object?>{'id': id, 'day': day, ...fields, 'count': add});
        rows++;
      } else {
        final Object? count = existing.first['count'];
        await _records.update(
            dailyCollection,
            <String, Object?>{'count': (count is int ? count : int.tryParse('$count') ?? 0) + add},
            where: DVFilter.equals('id', id));
      }
    }
    _rowsOn
      ..clear()
      ..[day] = rows;

    if (sampleCap > 0) {
      int sampled = _sampledOn[day] ??= await _records.count(sampleCollection,
          where: DVFilter.equals('day', day));
      for (final DVInteraction i in events) {
        if (sampled >= sampleCap) break;
        await _records.insert(sampleCollection, <String, Object?>{
          'id': '${now.toUtc().microsecondsSinceEpoch}-${_sampleSeq++}',
          'day': day,
          'at': now.toUtc().toIso8601String(),
          'event': jsonEncode(i.toJson()),
        });
        sampled++;
      }
      _sampledOn
        ..clear()
        ..[day] = sampled;
    }
    return events.length;
  }

  Future<void> _maybeSweep(DateTime now) async {
    final DateTime? last = _sweptAt;
    if (last != null && now.difference(last) < const Duration(hours: 1)) return;
    _sweptAt = now;
    await _sweepAt(now);
  }

  /// Removes counts older than [retentionDays] and samples older than 30
  /// days (or the retention, when shorter). Answers how many went.
  Future<int> sweep() async {
    await ensure();
    return _sweepAt(_clock());
  }

  Future<int> _sweepAt(DateTime now) async {
    final String countsFrom =
        _day(now.subtract(Duration(days: retentionDays - 1)));
    final String samplesFrom = _day(
        now.subtract(Duration(days: math.min(30, retentionDays) - 1)));
    final int counts = await _records.delete(dailyCollection,
        where: DVFilter.compare('day', DVCompare.less, countsFrom));
    final int samples = await _records.delete(sampleCollection,
        where: DVFilter.compare('day', DVCompare.less, samplesFrom));
    return counts + samples;
  }

  Future<List<Map<String, Object?>>> _rows(int days) async {
    await ensure();
    final String from =
        _day(_clock().subtract(Duration(days: math.max(1, days) - 1)));
    return _records.find(dailyCollection,
        where: DVFilter.compare('day', DVCompare.greaterOrEqual, from),
        orderBy: const <DVSort>[DVSort('day')]);
  }

  static int _count(Map<String, Object?> row) {
    final Object? c = row['count'];
    return c is int ? c : int.tryParse('$c') ?? 0;
  }

  static List<Map<String, Object?>> _top(
    Map<String, (Map<String, Object?>, int)> tally, {
    int limit = 20,
  }) {
    final List<(Map<String, Object?>, int)> entries = tally.values.toList()
      ..sort(((Map<String, Object?>, int) a, (Map<String, Object?>, int) b) =>
          b.$2.compareTo(a.$2));
    return <Map<String, Object?>>[
      for (final (Map<String, Object?>, int) e in entries.take(limit))
        <String, Object?>{...e.$1, 'count': e.$2},
    ];
  }

  static void _add(Map<String, (Map<String, Object?>, int)> tally,
      Map<String, Object?> key, int count) {
    final String k = jsonEncode(key);
    final (Map<String, Object?>, int)? seen = tally[k];
    tally[k] = (key, (seen?.$2 ?? 0) + count);
  }

  /// The numbers for the last [days] days: totals, each day, the top pages,
  /// the top clicks, the referrers and the named events.
  Future<Map<String, Object?>> report({int days = 30}) async {
    final List<Map<String, Object?>> rows = await _rows(days);
    int pageViews = 0, visits = 0, clicks = 0, events = 0;
    final SplayTreeMap<String, Map<String, int>> byDay =
        SplayTreeMap<String, Map<String, int>>();
    final Map<String, (Map<String, Object?>, int)> pages =
        <String, (Map<String, Object?>, int)>{};
    final Map<String, (Map<String, Object?>, int)> taps =
        <String, (Map<String, Object?>, int)>{};
    final Map<String, (Map<String, Object?>, int)> referrers =
        <String, (Map<String, Object?>, int)>{};
    final Map<String, (Map<String, Object?>, int)> named =
        <String, (Map<String, Object?>, int)>{};
    for (final Map<String, Object?> row in rows) {
      final int n = _count(row);
      final Map<String, int> day = byDay.putIfAbsent('${row['day']}',
          () => <String, int>{'pageViews': 0, 'visits': 0, 'clicks': 0, 'events': 0});
      final bool entry = row['entry'] == 1 || row['entry'] == true;
      switch (DVInteractionKind.fromWire(row['kind'])) {
        case DVInteractionKind.pageView:
          pageViews += n;
          day['pageViews'] = day['pageViews']! + n;
          _add(pages, <String, Object?>{'route': row['route']}, n);
          if (entry) {
            visits += n;
            day['visits'] = day['visits']! + n;
            _add(referrers, <String, Object?>{
              'referrer': row['referrer'] ?? '(direct)',
              'source': ?row['source'],
              'medium': ?row['medium'],
              'campaign': ?row['campaign'],
            }, n);
          }
        case DVInteractionKind.click:
          clicks += n;
          day['clicks'] = day['clicks']! + n;
          _add(taps, <String, Object?>{
            'name': row['name'] ?? '(unnamed)',
            'route': row['route'],
            'destination': ?row['destination'],
            'outbound': ?row['outbound'],
          }, n);
        case DVInteractionKind.event:
          events += n;
          day['events'] = day['events']! + n;
          _add(named, <String, Object?>{'name': row['name']}, n);
          _add(taps, <String, Object?>{
            'name': row['element'] ?? row['name'],
            // The control's own words when it had any; the event alone, once,
            // when it had none.
            if (row['element'] != null) 'event': row['name'],
            'route': row['route'],
            'destination': ?row['destination'],
            'outbound': ?row['outbound'],
          }, n);
        case null:
          break;
      }
    }
    final DateTime now = _clock();
    return <String, Object?>{
      'from': _day(now.subtract(Duration(days: math.max(1, days) - 1))),
      'to': _day(now),
      'days': days,
      'totals': <String, Object?>{
        'pageViews': pageViews,
        'visits': visits,
        'clicks': clicks,
        'events': events,
      },
      'byDay': <Object?>[
        for (final MapEntry<String, Map<String, int>> d in byDay.entries)
          <String, Object?>{'day': d.key, ...d.value},
      ],
      'topPages': _top(pages),
      'topClicks': _top(taps),
      'referrers': _top(referrers),
      'events': _top(named),
    };
  }

  /// The daily counts for the last [days] days as plain JSON, for a
  /// spreadsheet or another tool.
  Future<Map<String, Object?>> export({int days = 395}) async {
    final List<Map<String, Object?>> rows = await _rows(days);
    return <String, Object?>{
      'generatedAt': _clock().toUtc().toIso8601String(),
      'retentionDays': retentionDays,
      'daily': <Object?>[
        for (final Map<String, Object?> row in rows)
          <String, Object?>{
            for (final MapEntry<String, Object?> e in row.entries)
              if (e.key != 'id' && e.value != null) e.key: e.value,
          },
      ],
    };
  }
}

/// What became of one batch.
final class DVInteractionIngestResult {
  const DVInteractionIngestResult(this.status, {this.stored = 0});

  /// 204 counted (or dropped on purpose), 400 not a batch, 413 too large,
  /// 429 the source is past its budget, 503 nowhere to keep it.
  final int status;
  final int stored;
}

/// The public route a client's batches arrive at:
/// `<apiBasePath>/_dartvel/analytics/collect`.
///
/// Public like the page that sends to it, so what it takes is narrow: a
/// small JSON body, at most [maxEventsPerBatch] events, each cleaned again
/// here, and a budget per client source. A request carrying `Sec-GPC: 1` or
/// `DNT: 1` is answered 204 and kept nowhere when the application honours
/// them -- the browser said it, whatever the page did.
class DVInteractionIngest {
  DVInteractionIngest({
    required this.store,
    this.maxBytes = 16384,
    this.perSourcePerMinute = 240,
    this.respectDoNotTrack = true,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Where the generated backend serves it, under the API base path.
  static const String path = '/_dartvel/analytics/collect';

  /// Events taken from one batch; the rest are dropped.
  static const int maxEventsPerBatch = 50;

  final DVInteractionStore store;
  final int maxBytes;

  /// Events counted per client source per minute.
  final int perSourcePerMinute;
  final bool respectDoNotTrack;
  final DateTime Function() _clock;
  final Map<String, ListQueue<(DateTime, int)>> _fromSource =
      <String, ListQueue<(DateTime, int)>>{};

  /// Accepts one batch from [source] (the client's key as
  /// `DVClientAddress.sourceOf` gives it), with the request's [headers].
  Future<DVInteractionIngestResult> accept(
    List<int> body, {
    String source = DVClientAddress.unknownSource,
    Map<String, String> headers = const <String, String>{},
  }) async {
    if (body.length > maxBytes) return const DVInteractionIngestResult(413);
    if (respectDoNotTrack) {
      for (final MapEntry<String, String> h in headers.entries) {
        final String name = h.key.toLowerCase();
        if ((name == 'sec-gpc' || name == 'dnt') && h.value.trim() == '1') {
          return const DVInteractionIngestResult(204);
        }
      }
    }
    final List<DVInteraction> events = <DVInteraction>[];
    try {
      final Object? json = jsonDecode(utf8.decode(body));
      if (json is! Map || json['events'] is! List) {
        return const DVInteractionIngestResult(400);
      }
      for (final Object? raw in (json['events'] as List<Object?>)
          .take(maxEventsPerBatch)) {
        final DVInteraction? event = DVInteraction.fromJson(raw);
        if (event != null) events.add(event);
      }
    } on Object {
      return const DVInteractionIngestResult(400);
    }
    if (events.isEmpty) return const DVInteractionIngestResult(204);

    final DateTime now = _clock();
    _fromSource.removeWhere((String _, ListQueue<(DateTime, int)> q) {
      while (q.isNotEmpty &&
          now.difference(q.first.$1) >= const Duration(minutes: 1)) {
        q.removeFirst();
      }
      return q.isEmpty;
    });
    final ListQueue<(DateTime, int)> recent =
        _fromSource[source] ?? ListQueue<(DateTime, int)>();
    final int spent =
        recent.fold<int>(0, (int sum, (DateTime, int) e) => sum + e.$2);
    if (spent + events.length > perSourcePerMinute) {
      return const DVInteractionIngestResult(429);
    }
    try {
      final int stored = await store.ingest(events);
      recent.add((now, events.length));
      _fromSource[source] = recent;
      return DVInteractionIngestResult(204, stored: stored);
    } on Object {
      // The store's error may quote what it could not insert; it is not
      // logged here and not answered.
      return const DVInteractionIngestResult(503);
    }
  }
}
