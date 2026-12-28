/// Studio's Activity log: what was done to the application, by whom, when.
///
/// One append-only table in the application's database, written at the
/// places things happen -- every write the Studio API accepts, and the
/// application's own sign-in and sign-out -- through one recorder,
/// [DVStudioActivity.record], that never fails the request it records. The
/// log is best effort by design: a log that is down, slow or full costs an
/// entry, never the edit, the publish or the sign-in it would have described.
///
/// What an entry never holds: a password, a token, a one-time code, or the
/// value of a field marked `@DVModel.sensitiveField()` -- a sensitive field
/// is recorded as changed and nothing more, as record history records it.
/// The client address is cut short (an IPv4 address to its /24, an IPv6 one
/// to its /48): enough to tell one office from another, not one person.
///
/// Entries are kept for the retention the owner sets on the Activity screen,
/// 90 days unless changed, and pruned cheaply as new entries arrive.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../auth/auth_events.dart';
import '../data/record_history.dart' show DVFieldChange;
import '../database/adapter.dart';
import '../database/records.dart';
import '../events/events.dart' show DVEventSubscription, DVEvents;
import '../observability/observability.dart' show DVObservability;
import '../tenancy/tenants.dart';
import 'studio_activity_table.dart';

export 'studio_activity_table.dart'
    show dvStudioActivityTable, dvStudioActivityShape, dvEraseStudioActivityOf;

/// The action a caller needs to change how long the Activity log is kept.
///
/// Reading the log takes the Studio grant like every screen; shortening it
/// is how a log is emptied, so by default only the application's owner may.
/// An application that knows its operators registers its own answer with
/// `registerAction(dvStudioActivitySettingsAction, ...)`.
const String dvStudioActivitySettingsAction = 'Studio.activitySettings';

/// What kind of thing an entry records.
enum DVStudioActivityKind {
  studioEdit('studio-edit', 'Studio edit'),
  publish('publish', 'Published'),
  recordCreated('record-created', 'Record created'),
  recordUpdated('record-updated', 'Record changed'),
  recordDeleted('record-deleted', 'Record deleted'),
  signIn('sign-in', 'Signed in'),
  signInFailed('sign-in-failed', 'Sign-in refused'),
  signOut('sign-out', 'Signed out'),
  settingChanged('setting-changed', 'Setting changed'),
  accessGranted('access-granted', 'Access given'),
  accessRevoked('access-revoked', 'Access taken away'),
  moduleSwitched('module-switched', 'Module switched');

  const DVStudioActivityKind(this.id, this.label);

  /// The name it is stored and filtered by, and the one an address carries.
  final String id;

  /// What a person reads.
  final String label;

  /// The kind [id] names, or null.
  static DVStudioActivityKind? byId(String? id) {
    for (final DVStudioActivityKind kind in values) {
      if (kind.id == id) return kind;
    }
    return null;
  }
}

/// One thing that happened.
class DVStudioActivityEntry {
  DVStudioActivityEntry({
    String? id,
    required this.at,
    this.tenant,
    this.userId,
    this.email,
    required this.kind,
    this.screen,
    this.object,
    required this.summary,
    this.source,
    this.changes = const <String, DVFieldChange>{},
  }) : id = id ?? _newId(at);

  /// Sorts with the time, so two entries in one millisecond keep an order.
  final String id;

  /// When, in UTC.
  final DateTime at;

  /// The tenant it happened on; the request's when not given.
  final String? tenant;

  /// Who: the account id, and its address where one is known. Both null for
  /// something no account did (a refused sign-in names the address typed).
  final String? userId;
  final String? email;

  final DVStudioActivityKind kind;

  /// The Studio screen and the object in it the entry is about, so the entry
  /// links to `<mount>/<screen>/<object>`.
  final String? screen;
  final String? object;

  /// One plain sentence.
  final String summary;

  /// The client address, already cut short.
  final String? source;

  /// For a changed record: each field that changed, a sensitive one
  /// redacted.
  final Map<String, DVFieldChange> changes;

  /// The Studio address of the object, under [mount], or null.
  String? href(String mount) {
    final String? on = screen;
    if (on == null || on.isEmpty) return null;
    final String? what = object;
    if (what == null || what.isEmpty) return '$mount/$on';
    final String path = what.replaceFirst(RegExp('^/+'), '');
    return path.isEmpty ? '$mount/$on' : '$mount/$on/$path';
  }

  Map<String, Object?> toJson({String? mount}) => <String, Object?>{
        'id': id,
        'at': at.toUtc().toIso8601String(),
        'userId': userId,
        'email': email,
        'kind': kind.id,
        'kindLabel': kind.label,
        'screen': screen,
        'object': object,
        if (mount != null) 'href': href(mount),
        'summary': summary,
        'source': source,
        'changes': <String, Object?>{
          for (final MapEntry<String, DVFieldChange> change in changes.entries)
            change.key: change.value.toJson(),
        },
      };

  Map<String, Object?> _toRow(String tenant) => <String, Object?>{
        'id': id,
        'at': at.toUtc().millisecondsSinceEpoch,
        'tenant': tenant,
        'user_id': userId,
        'user_email': email,
        'kind': kind.id,
        'screen': screen,
        'object': object,
        'summary': summary,
        'source': source,
        'changes': changes.isEmpty
            ? null
            : jsonEncode(<String, Object?>{
                for (final MapEntry<String, DVFieldChange> change
                    in changes.entries)
                  change.key: change.value.toJson(),
              }),
      };

  static DVStudioActivityEntry? _fromRow(Map<String, Object?> row) {
    final DVStudioActivityKind? kind = DVStudioActivityKind.byId('${row['kind']}');
    if (kind == null) return null;
    String? text(String key) {
      final Object? value = row[key];
      return value == null || '$value'.isEmpty ? null : '$value';
    }

    Map<String, DVFieldChange> changes = const <String, DVFieldChange>{};
    final String? stored = text('changes');
    if (stored != null) {
      try {
        final Object? decoded = jsonDecode(stored);
        if (decoded is Map) {
          changes = <String, DVFieldChange>{
            for (final MapEntry<Object?, Object?> change in decoded.entries)
              if (change.value is Map)
                '${change.key}': DVFieldChange.fromJson(
                    (change.value! as Map).cast<String, Object?>()),
          };
        }
      } on FormatException {
        // An unreadable change list is left out, not the entry.
      }
    }
    return DVStudioActivityEntry(
      id: '${row['id']}',
      at: DateTime.fromMillisecondsSinceEpoch(
          (row['at'] as num?)?.toInt() ?? int.tryParse('${row['at']}') ?? 0,
          isUtc: true),
      tenant: text('tenant'),
      userId: text('user_id'),
      email: text('user_email'),
      kind: kind,
      screen: text('screen'),
      object: text('object'),
      summary: '${row['summary'] ?? ''}',
      source: text('source'),
      changes: changes,
    );
  }

  static final math.Random _random = math.Random.secure();

  /// Counts the ids this process made, so two entries in one millisecond
  /// still sort in the order they were made.
  static int _made = 0;

  static String _newId(DateTime at) {
    const String alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final String time = at.toUtc().millisecondsSinceEpoch
        .toRadixString(36)
        .padLeft(9, '0');
    final String order = (_made++ % 0x7fffffff).toRadixString(36).padLeft(6, '0');
    return '$time$order${String.fromCharCodes(<int>[
      for (int i = 0; i < 4; i++)
        alphabet.codeUnitAt(_random.nextInt(alphabet.length)),
    ])}';
  }

  @override
  String toString() => 'DVStudioActivityEntry(${kind.id}: $summary)';
}

/// Which entries a view shows: each part optional, all of them together.
///
/// Carried in the address as a query (`?kind=sign-in&who=ada`), so a
/// filtered view has a URL of its own that can be bookmarked and shared, and
/// the export of a view holds exactly what the view shows.
class DVStudioActivityFilter {
  const DVStudioActivityFilter({
    this.who,
    this.kind,
    this.object,
    this.from,
    this.to,
    this.text,
  });

  /// From an address's query. Unknown or empty parameters are ignored.
  factory DVStudioActivityFilter.fromQuery(Map<String, String> query) {
    String? value(String key) {
      final String? raw = query[key]?.trim();
      return raw == null || raw.isEmpty ? null : raw;
    }

    DateTime? day(String key) {
      final String? raw = value(key);
      if (raw == null) return null;
      final DateTime? parsed = DateTime.tryParse(raw);
      return parsed == null
          ? null
          : DateTime.utc(parsed.year, parsed.month, parsed.day);
    }

    return DVStudioActivityFilter(
      who: value('who'),
      kind: DVStudioActivityKind.byId(value('kind')),
      object: value('object'),
      from: day('from'),
      to: day('to'),
      text: value('q'),
    );
  }

  /// An account id, or part of an address.
  final String? who;
  final DVStudioActivityKind? kind;

  /// `<screen>` or `<screen>/<object>`: entries about it, or about anything
  /// under it (`models/Order` holds every Order record's entries).
  final String? object;

  /// The first and the last day shown, both whole days in UTC.
  final DateTime? from;
  final DateTime? to;

  /// Words in the summary, in any case.
  final String? text;

  bool get isEmpty =>
      who == null &&
      kind == null &&
      object == null &&
      from == null &&
      to == null &&
      text == null;

  /// The query this filter is carried in, without empty parts.
  Map<String, String> toQuery() => <String, String>{
        if (who != null) 'who': who!,
        if (kind != null) 'kind': kind!.id,
        if (object != null) 'object': object!,
        if (from != null) 'from': _day(from!),
        if (to != null) 'to': _day(to!),
        if (text != null) 'q': text!,
      };

  /// [toQuery] as a string, `''` or `a=b&c=d`.
  String get queryString => Uri(queryParameters: toQuery().isEmpty ? null : toQuery()).query;

  DVFilter? _where(String tenant) {
    final List<DVFilter> parts = <DVFilter>[DVFilter.equals('tenant', tenant)];
    final String? person = who;
    if (person != null) {
      parts.add(DVFilter.any(<DVFilter>[
        DVFilter.equals('user_id', person),
        DVFilter.text('user_email', DVTextMatch.contains, person),
      ]));
    }
    if (kind != null) parts.add(DVFilter.equals('kind', kind!.id));
    final String? about = object;
    if (about != null) {
      final String trimmed = about.replaceFirst(RegExp('^/+'), '');
      final int slash = trimmed.indexOf('/');
      final String screen = slash < 0 ? trimmed : trimmed.substring(0, slash);
      final String rest = slash < 0 ? '' : trimmed.substring(slash + 1);
      parts.add(DVFilter.equals('screen', screen));
      if (rest.isNotEmpty) {
        parts.add(DVFilter.any(<DVFilter>[
          DVFilter.equals('object', rest),
          DVFilter.equals('object', '/$rest'),
          DVFilter.text('object', DVTextMatch.startsWith, '$rest/',
              caseSensitive: true),
        ]));
      }
    }
    if (from != null) {
      parts.add(DVFilter.compare(
          'at', DVCompare.greaterOrEqual, from!.millisecondsSinceEpoch));
    }
    if (to != null) {
      parts.add(DVFilter.compare('at', DVCompare.less,
          to!.add(const Duration(days: 1)).millisecondsSinceEpoch));
    }
    if (text != null) {
      parts.add(DVFilter.text('summary', DVTextMatch.contains, text!));
    }
    return DVFilter.all(parts);
  }

  static String _day(DateTime day) =>
      day.toUtc().toIso8601String().substring(0, 10);
}

/// One page of a view.
class DVStudioActivityPage {
  const DVStudioActivityPage({
    required this.entries,
    required this.total,
    required this.page,
    required this.per,
  });

  final List<DVStudioActivityEntry> entries;

  /// How many entries the whole view has.
  final int total;

  /// Which page this is, from 1, and how many a page holds.
  final int page;
  final int per;

  int get pages => total == 0 ? 1 : (total + per - 1) ~/ per;
}

/// The Activity log of one application's database.
class DVStudioActivity {
  DVStudioActivity(this.database);

  final DVDatabaseAdapter database;

  /// The clock entries are stamped and pruned by. For a test.
  static DateTime Function() clock = DateTime.now;

  /// How long entries are kept unless the owner says otherwise.
  static const int defaultRetentionDays = 90;

  /// The longest retention the screen accepts: ten years.
  static const int maxRetentionDays = 3650;

  /// The most entries being written at once. Past it an entry is dropped
  /// (and said so in the log) rather than queued without bound behind a
  /// database that has stopped answering.
  static const int maxInFlight = 64;

  /// How long one entry may take to write before it is given up on.
  static const Duration writeTimeout = Duration(seconds: 2);

  static int _inFlight = 0;

  /// When each database was last pruned, so a busy log prunes at most hourly.
  static final Expando<DateTime> _prunedAt = Expando<DateTime>();

  /// The one subscription to the sign-in events, however many Studio
  /// servers the process holds: each would otherwise record every sign-in.
  static DVEventSubscription? _signIns;

  static const String _settingsTable = 'dv_studio_activity_settings';
  static const DVRecordShape _settingsShape = DVRecordShape(
    collection: _settingsTable,
    key: 'name',
    fields: <String, DVFieldType>{
      'name': DVFieldType.text,
      'value': DVFieldType.text,
    },
  );

  DVRecordAdapter get _records => DVRecordAdapter.over(database);

  static final Expando<Future<void>> _ready = Expando<Future<void>>();

  Future<void> _ensure() => _ready[database] ??= () async {
        await _records.ensure(dvStudioActivityShape);
        await _records.ensure(_settingsShape);
      }();

  /// Adds [entry]. Never throws and never waits longer than [writeTimeout]:
  /// whatever went wrong is logged by its type and the caller carries on.
  Future<void> record(DVStudioActivityEntry entry) async {
    if (_inFlight >= maxInFlight) {
      DVObservability.logger.warn(
          'An Activity entry was dropped: $maxInFlight are already being written.');
      return;
    }
    _inFlight++;
    try {
      await () async {
        await _ensure();
        // Before the insert, so the entry being written is never the one a
        // prune takes.
        await _pruneNowAndThen();
        await _records.insert(dvStudioActivityTable,
            entry._toRow(entry.tenant ?? const DVTenants().currentTenant));
      }()
          .timeout(writeTimeout);
    } on Object catch (error) {
      _ready[database] = null;
      DVObservability.logger.warn(
          'An Activity entry could not be written (${error.runtimeType}); '
          'the request carried on.');
    } finally {
      _inFlight--;
    }
  }

  Future<void> _pruneNowAndThen() async {
    final DateTime now = clock().toUtc();
    final DateTime? last = _prunedAt[database];
    if (last != null && now.difference(last) < const Duration(hours: 1)) return;
    _prunedAt[database] = now;
    await prune();
  }

  /// Removes the entries older than the retention, and answers how many.
  Future<int> prune() async {
    await _ensure();
    final int days = await retentionDays();
    final DateTime cutoff = clock().toUtc().subtract(Duration(days: days));
    final DVFilter old = DVFilter.compare(
        'at', DVCompare.less, cutoff.millisecondsSinceEpoch);
    final int count = await _records.count(dvStudioActivityTable, where: old);
    if (count > 0) await _records.delete(dvStudioActivityTable, where: old);
    return count;
  }

  /// One page of the entries [filter] picks on the request's tenant, newest
  /// first.
  Future<DVStudioActivityPage> list(
    DVStudioActivityFilter filter, {
    int page = 1,
    int per = 50,
  }) async {
    await _ensure();
    page = math.max(1, page);
    per = per.clamp(1, 500);
    final DVFilter? where = filter._where(const DVTenants().currentTenant);
    final int total = await _records.count(dvStudioActivityTable, where: where);
    final List<Map<String, Object?>> rows = await _records.find(
      dvStudioActivityTable,
      where: where,
      orderBy: const <DVSort>[
        DVSort('at', descending: true),
        DVSort('id', descending: true),
      ],
      limit: per,
      offset: (page - 1) * per,
    );
    return DVStudioActivityPage(
      entries: <DVStudioActivityEntry>[
        for (final Map<String, Object?> row in rows)
          if (DVStudioActivityEntry._fromRow(row) case final DVStudioActivityEntry entry)
            entry,
      ],
      total: total,
      page: page,
      per: per,
    );
  }

  /// Every entry [filter] picks, newest first, up to [limit]: an export.
  Future<List<DVStudioActivityEntry>> all(
    DVStudioActivityFilter filter, {
    int limit = 100000,
  }) async {
    final List<DVStudioActivityEntry> entries = <DVStudioActivityEntry>[];
    for (int page = 1; entries.length < limit; page++) {
      final DVStudioActivityPage read = await list(filter, per: 500, page: page);
      entries.addAll(read.entries);
      if (read.entries.length < 500) break;
    }
    return entries.take(limit).toList();
  }

  /// The entry with [id] on the request's tenant, or null.
  Future<DVStudioActivityEntry?> entry(String id) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await _records.find(
      dvStudioActivityTable,
      where: DVFilter.all(<DVFilter>[
        DVFilter.equals('id', id),
        DVFilter.equals('tenant', const DVTenants().currentTenant),
      ]),
      limit: 1,
    );
    return rows.isEmpty ? null : DVStudioActivityEntry._fromRow(rows.single);
  }

  /// How many days entries are kept.
  Future<int> retentionDays() async {
    await _ensure();
    final List<Map<String, Object?>> rows = await _records.find(_settingsTable,
        where: DVFilter.equals('name', 'retentionDays'), limit: 1);
    final int? stored = rows.isEmpty ? null : int.tryParse('${rows.single['value']}');
    return stored == null || stored < 1 ? defaultRetentionDays : stored;
  }

  /// Keeps entries for [days] days from now on, and prunes at once.
  Future<void> setRetentionDays(int days) async {
    if (days < 1 || days > maxRetentionDays) {
      throw RangeError.range(days, 1, maxRetentionDays, 'days');
    }
    await _ensure();
    await _records.delete(_settingsTable,
        where: DVFilter.equals('name', 'retentionDays'));
    await _records.insert(_settingsTable,
        <String, Object?>{'name': 'retentionDays', 'value': '$days'});
    await prune();
  }

  /// Records the application's sign-ins, refused sign-ins and sign-outs in
  /// this log, in place of whichever log recorded them before.
  void listenToSignIns() {
    _signIns?.cancel();
    _signIns = const DVEvents().listen<DVAuthEvent>((DVAuthEvent event) async {
      final DVStudioActivityEntry? entry = switch (event) {
        DVLoggedIn(:final String userId, :final String email, :final String source) =>
          DVStudioActivityEntry(
            at: event.at,
            tenant: event.tenant,
            userId: userId,
            email: email,
            kind: DVStudioActivityKind.signIn,
            summary: '$email signed in.',
            source: dvStudioTruncateAddress(source),
          ),
        DVLoginFailed(:final String email, :final String source) =>
          DVStudioActivityEntry(
            at: event.at,
            tenant: event.tenant,
            email: email,
            kind: DVStudioActivityKind.signInFailed,
            summary: 'A sign-in as $email was refused: the password did not match.',
            source: dvStudioTruncateAddress(source),
          ),
        DVLockedOut(:final String scope, :final String source) =>
          DVStudioActivityEntry(
            at: event.at,
            tenant: event.tenant,
            kind: DVStudioActivityKind.signInFailed,
            summary: 'Sign-ins were paused after too many tries '
                '(${scope == 'account' ? 'for one account' : 'from one place'}).',
            source: dvStudioTruncateAddress(source),
          ),
        DVLoggedOut(:final String userId, :final String source) =>
          DVStudioActivityEntry(
            at: event.at,
            tenant: event.tenant,
            userId: userId,
            kind: DVStudioActivityKind.signOut,
            summary: 'Signed out.',
            source: dvStudioTruncateAddress(source),
          ),
        _ => null,
      };
      if (entry != null) await record(entry);
    });
  }

  /// The entries as CSV, one row each, with a header row. A cell a
  /// spreadsheet would run as a formula is written as text.
  static String toCsv(List<DVStudioActivityEntry> entries, {String? mount}) {
    String cell(Object? value) {
      String text = '${value ?? ''}';
      if (text.isNotEmpty && '=+-@\t\r'.contains(text[0])) text = "'$text";
      return '"${text.replaceAll('"', '""')}"';
    }

    final StringBuffer csv = StringBuffer()
      ..write('When,Who,Account id,What,Screen,Object,Summary,From,Changed fields\r\n');
    for (final DVStudioActivityEntry entry in entries) {
      csv
        ..write(<Object?>[
          entry.at.toUtc().toIso8601String(),
          entry.email,
          entry.userId,
          entry.kind.label,
          entry.screen,
          entry.object,
          entry.summary,
          entry.source,
          entry.changes.keys.join(' '),
        ].map(cell).join(','))
        ..write('\r\n');
    }
    return csv.toString();
  }
}

/// [address] cut short: an IPv4 address to its /24 (`203.0.113.0`), an IPv6
/// one to its /48 (`2001:db8:85a3::`). Anything else is kept as it is only
/// when it holds no digits -- `unknown` -- and dropped otherwise.
String? dvStudioTruncateAddress(String? address) {
  if (address == null) return null;
  String value = address.trim();
  if (value.isEmpty) return null;
  final int slash = value.indexOf('/');
  if (slash >= 0) value = value.substring(0, slash);
  if (value.startsWith('[')) {
    final int close = value.indexOf(']');
    if (close > 0) value = value.substring(1, close);
  }
  final RegExp v4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(:\d+)?$');
  final Match? four = v4.firstMatch(value.replaceFirst('::ffff:', ''));
  if (four != null) return '${four[1]}.${four[2]}.${four[3]}.0';
  if (value.contains(':')) {
    final List<String> halves = value.split('::');
    final List<String> head = halves.first.isEmpty ? <String>[] : halves.first.split(':');
    final List<String> groups = <String>[
      ...head,
      if (halves.length > 1)
        ...List<String>.filled(
            8 - head.length - (halves[1].isEmpty ? 0 : halves[1].split(':').length), '0'),
      if (halves.length > 1 && halves[1].isNotEmpty) ...halves[1].split(':'),
    ];
    if (groups.length < 3) return null;
    final List<String> kept = <String>[
      for (final String group in groups.take(3))
        (int.tryParse(group, radix: 16) ?? 0).toRadixString(16),
    ];
    while (kept.isNotEmpty && kept.last == '0') {
      kept.removeLast();
    }
    return '${kept.join(':')}::';
  }
  return RegExp(r'\d').hasMatch(value) ? null : value;
}

/// What the Activity screen's server-rendered document carries: the first
/// page of the view [query] filters, or the one entry [entryId] names, with
/// every link under [mount]. Null when there is nothing to read (a database
/// that refuses), so the document says so rather than failing the page.
Future<Map<String, Object?>?> dvStudioActivityReport(
  DVDatabaseAdapter database, {
  required String mount,
  Map<String, String> query = const <String, String>{},
  String entryId = '',
}) async {
  try {
    final DVStudioActivity activity = DVStudioActivity(database);
    final DVStudioActivityFilter filter = DVStudioActivityFilter.fromQuery(query);
    final DVStudioActivityEntry? entry =
        entryId.isEmpty ? null : await activity.entry(entryId);
    final DVStudioActivityPage page = await activity.list(
      filter,
      page: int.tryParse(query['page'] ?? '') ?? 1,
      per: 50,
    );
    return <String, Object?>{
      if (entry != null) 'entry': entry.toJson(mount: mount),
      'entries': <Object?>[
        for (final DVStudioActivityEntry each in page.entries)
          each.toJson(mount: mount),
      ],
      'total': page.total,
      'page': page.page,
      'pages': page.pages,
      'filters': filter.toQuery(),
      'query': filter.queryString,
      'retentionDays': await activity.retentionDays(),
    };
  } on Object {
    return null;
  }
}
