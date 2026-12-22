// A generated model's rows, erased.
//
// Erasure, retention sweeps, change capture, record history and a generated
// form's save all write a row only at the version they read. Generated
// models used to persist with a delete and an insert and no version at all,
// so their tables had no _dv_version column and `dartvel privacy erase`
// refused every real application; only tables made by hand through
// DVRecordTable could be erased.
//
// So this does what an application does, end to end. It generates a project
// whose models declare subject paths, with a table left over from before the
// version column existed and rows already in it. It migrates that table with
// `dartvel db migrate`'s own code, then creates, updates and deletes records
// through the generated API under `flutter test` against the same SQLite
// file. Last, it erases a subject through `dartvel privacy erase` and reads
// the database afterwards.
//
// The silent failures it is here for: rows migrated with a NULL version that
// no conditional write matches; a generated update that does not move the
// version, so a stale save succeeds; history not recording a generated write,
// or surviving its erasure; and an update landing between an erasure's read
// and its write being erased from the stale read.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/db_command.dart';
import 'package:dartvel_cli/src/commands/privacy_command.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:dartvel_cli/src/templates/project_templates.dart' show dvMaterialUiVersion;
import 'package:dartvel_core/dartvel.dart' show SqliteDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVRecordTable;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _page = '''
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Home')
@pragma('vm:entry-point')
Widget _indexPage(BuildContext context) => const DVText('Home');
''';

const String _user = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(subject: DVSubject.self, retain: DVRetention.indefinite)
@pragma('vm:entry-point')
class _User {
  final String id;
  final String email;
  @DVModel.sensitiveField()
  final String nationalId;
  const _User({required this.id, required this.email, required this.nationalId});
}
''';

const String _order = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(subject: #userId, retain: DVRetention.indefinite, history: DVHistory(keep: Duration(days: 365)))
@pragma('vm:entry-point')
class _Order {
  final String id;
  final String userId;
  final String note;
  const _Order({required this.id, required this.userId, required this.note});
}
''';

const String _invoice = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(softDelete: true)
@pragma('vm:entry-point')
class _Invoice {
  final String id;
  final String number;
  const _Invoice({required this.id, required this.number});
}
''';

const String _team = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class _Team {
  final String id;
  final String name;
  const _Team({required this.id, required this.name});
}
''';

const String _member = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class _Member {
  final String id;
  final Team team;
  final Team? mentorTeam;
  @DVModel.embedded()
  final Team snapshot;
  const _Member({required this.id, required this.team, this.mentorTeam, required this.snapshot});
}
''';

const String _tally = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(version: false)
@pragma('vm:entry-point')
class _Tally {
  final String id;
  final int count;
  const _Tally({required this.id, required this.count});
}
''';

/// Runs inside the generated project, against the SQLite file the outer test
/// migrated and later erases.
const String _writes = r'''
import 'dart:async';

import 'package:dartvel_core/framework.dart';
import 'package:model_versions_probe/dartvel_client/dartvel_client.dart';
import 'package:model_versions_probe/dartvel_client/privacy.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final String dbPath = const String.fromEnvironment('DB');

/// Holds the first statement [hold] matches until the test lets it go.
class Pausing implements DVDatabaseAdapter {
  Pausing(this.inner);
  final DVDatabaseAdapter inner;
  bool Function(String sql, List<Object?> params)? hold;
  final Completer<void> reached = Completer<void>();
  final Completer<void> proceed = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]) =>
      inner.query(sql, params);

  @override
  Future<int> execute(String sql, [List<Object?>? params]) async {
    final matcher = hold;
    if (matcher != null && matcher(sql, params ?? const <Object?>[])) {
      hold = null;
      reached.complete();
      await proceed.future;
    }
    return inner.execute(sql, params);
  }
}

Future<int> version(SqliteDVDatabaseAdapter db, String table, String id) async =>
    ((await db.query('SELECT _dv_version FROM $table WHERE id = ?', <Object?>[id]))
            .single['_dv_version']! as num)
        .toInt();

void main() {
  late SqliteDVDatabaseAdapter db;

  setUp(() {
    db = SqliteDVDatabaseAdapter.file(dbPath);
    DV.Database.configure(db);
  });

  tearDown(() async {
    await DVModelSync.reset();
    db.close();
  });

  test('a row from before the version column is updated at version one', () async {
    final User? old = await User.find('legacy');
    expect(old, isNotNull);
    expect(await version(db, 'users', 'legacy'), 1);
    await old!.copyWith(email: 'legacy@example.org').save();
    expect(await version(db, 'users', 'legacy'), 2);
    expect((await User.find('legacy'))!.email, 'legacy@example.org');
  });

  test('every generated write moves the version, and a stale save is refused', () async {
    await const User(id: '1042', email: 'ada@example.com', nationalId: 'X-1').save();
    await const User(id: '7', email: 'bob@example.com', nationalId: 'X-2').save();
    await const Order(id: 'o1', userId: '1042', note: 'first').save();
    expect(await version(db, 'orders', 'o1'), 1);

    final Order read = (await Order.find('o1'))!;
    final Order alsoRead = (await Order.find('o1'))!;
    final Order second = read.copyWith(note: 'second');
    await second.save();
    expect(await version(db, 'orders', 'o1'), 2);
    // `read` itself still holds version one: saving another copy of it is
    // the same lost update as saving alsoRead.
    await expectLater(
      read.copyWith(note: 'also stale').save(),
      throwsA(isA<DVConflictError>()),
    );

    await expectLater(
      alsoRead.copyWith(note: 'lost update').save(),
      throwsA(isA<DVConflictError>()),
    );
    expect((await Order.find('o1'))!.note, 'second');
    await expectLater(Order.destroy(alsoRead), throwsA(isA<DVConflictError>()));
    expect(await Order.find('o1'), isNotNull);

    // The model that did the write holds the version it wrote, so it, and a
    // copy of it, can save again.
    await second.copyWith(note: 'third').save();
    expect(await version(db, 'orders', 'o1'), 3);

    await const Order(id: 'o2', userId: '1042', note: 'second order').save();
    await const Order(id: 'o3', userId: '7', note: "bob's").save();
  });

  test('a model built by hand is refused over a stored row, and the row is kept', () async {
    await const Order(id: 'desk', userId: '7', note: 'as stored').save();
    final int before = await version(db, 'orders', 'desk');

    // Two writers. One reads the order; the other builds one by hand with
    // the same id, having read nothing.
    final Order reader = (await Order.find('desk'))!;
    const Order handBuilt = Order(id: 'desk', userId: '7', note: 'blind write');

    DVConflictError? refused;
    try {
      await handBuilt.save();
    } on DVConflictError catch (error) {
      refused = error;
    }
    expect(refused, isNotNull, reason: 'a write that read nothing replaced the row');
    expect(refused!.code, 'DV-HISTORY-001');
    expect(refused.base, isNull);
    expect(refused.expectedVersion, isNull);
    expect(refused.theirs['note'], 'as stored');
    expect((await Order.find('desk'))!.note, 'as stored');
    expect(await version(db, 'orders', 'desk'), before);

    // The writer who read is not affected by the refused one.
    await reader.copyWith(note: 'edited after reading').save();
    expect((await Order.find('desk'))!.note, 'edited after reading');

    // Replacing without reading is a decision, and says so at the call.
    await const Order(id: 'desk', userId: '7', note: 'replaced on purpose')
        .save(onConflict: DVConflict.lastWriteWins);
    expect((await Order.find('desk'))!.note, 'replaced on purpose');
  });

  test('a model the writer created saves again at the version it wrote', () async {
    final Order created = Order(id: 'fresh', userId: '7', note: 'new');
    await created.save();
    await created.copyWith(note: 'then edited').save();
    expect((await Order.find('fresh'))!.note, 'then edited');
  });

  testWidgets('an edit made in the generated form saves at the version it read', (WidgetTester tester) async {
    final Order loaded = (await tester.runAsync<Order?>(() async {
      await const Order(id: 'formed', userId: '7', note: 'before').save();
      return Order.find('formed');
    }))!;
    registerDartvelModels();
    // The form on an instance edits that instance, and saving is what it
    // does: nothing hands it a closure, so the row is the only observable.
    await tester.pumpWidget(MaterialApp(
      home: Material(child: loaded.Form()),
    ));
    await tester.pumpAndSettle();
    // Fields follow the serialized map: id, userId, note.
    await tester.enterText(find.byType(EditableText).at(2), 'typed in a form');
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      // The form's own save reaches the database, which needs real time.
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    final Order? stored = await tester.runAsync<Order?>(() => Order.find('formed'));
    expect(stored!.note, 'typed in a form');

    // The same form over a record that moved underneath it is refused.
    Object? error;
    await tester.runAsync(() async {
      try {
        await loaded.copyWith(note: 'stale').save();
      } catch (e) {
        error = e;
      }
    });
    expect(error, isA<DVConflictError>());
  });

  test('a soft-deleted invoice is marked, hidden, found withDeleted, and restored', () async {
    final List<DVModelChangeKind> kinds = <DVModelChangeKind>[];
    final sub = Invoice.changes.listen((DVModelChange<Invoice> c) => kinds.add(c.kind));

    await const Invoice(id: 'i1', number: 'INV-1').save();
    await const Invoice(id: 'i2', number: 'INV-2').save();
    await (await Invoice.find('i1'))!.destroy();

    expect(await Invoice.find('i1'), isNull);
    expect((await Invoice.all()).map((Invoice i) => i.id), <String>['i2']);
    expect((await Invoice.withDeleted.find('i1'))!.number, 'INV-1');
    expect((await Invoice.withDeleted.all()).map((Invoice i) => i.id).toSet(), <String>{'i1', 'i2'});
    // Marked, not removed.
    final List<Map<String, Object?>> row =
        await db.query("SELECT _dv_deleted_at FROM invoices WHERE id = 'i1'");
    expect(row.single['_dv_deleted_at'], isNotNull);

    final Invoice restored = await Invoice.restore('i1');
    expect(restored.number, 'INV-1');
    expect((await Invoice.find('i1'))!.number, 'INV-1');
    await Future<void>.delayed(.zero);
    expect(kinds, <DVModelChangeKind>[
      DVModelChangeKind.created,
      DVModelChangeKind.created,
      DVModelChangeKind.deleted,
      DVModelChangeKind.restored,
    ]);
    // The restored model was read at the version the restore wrote.
    await restored.copyWith(number: 'INV-1b').save();
    await sub.cancel();
  });

  test('observers see every write: a hook replaces, a veto writes nothing, after-hooks follow the stored change', () async {
    final List<String> seen = <String>[];
    final DVModelObservation observation = Invoice.observe(
      saving: (Invoice i) {
        seen.add('saving ${i.number}');
        return i.number == ' obs ' ? i.copyWith(number: 'OBS') : null;
      },
      creating: (Invoice i) {
        seen.add('creating ${i.number}');
        return null;
      },
      updating: (Invoice i) {
        seen.add('updating ${i.number}');
        if (i.number == 'veto') throw const DVModelVetoed('No.');
        return null;
      },
      created: (Invoice i) => seen.add('created ${i.number}'),
      updated: (Invoice i) => seen.add('updated ${i.number}'),
      saved: (Invoice i) => seen.add('saved ${i.number}'),
      deleting: (Invoice i) => seen.add('deleting ${i.number}'),
      deleted: (Invoice i) => seen.add('deleted ${i.number}'),
      restoring: (Invoice i) => seen.add('restoring ${i.number}'),
      restored: (Invoice i) => seen.add('restored ${i.number}'),
    );

    await const Invoice(id: 'obs1', number: ' obs ').save();
    expect((await Invoice.find('obs1'))!.number, 'OBS', reason: 'the replacement was written');
    expect(seen, <String>['saving  obs ', 'creating OBS', 'created OBS', 'saved OBS']);

    seen.clear();
    final Invoice stored = (await Invoice.find('obs1'))!;
    await expectLater(stored.copyWith(number: 'veto').save(), throwsA(isA<DVModelVetoed>()));
    expect((await Invoice.find('obs1'))!.number, 'OBS', reason: 'a veto writes nothing');
    expect(seen, <String>['saving veto', 'updating veto']);

    seen.clear();
    // A replacement keeps the version it was read at, so an update still saves.
    await stored.copyWith(number: 'OBS2').save();
    expect((await Invoice.find('obs1'))!.number, 'OBS2');
    expect(seen, <String>['saving OBS2', 'updating OBS2', 'updated OBS2', 'saved OBS2']);

    seen.clear();
    await (await Invoice.find('obs1'))!.destroy();
    await Invoice.restore('obs1');
    expect(seen, <String>['deleting OBS2', 'deleted OBS2', 'restoring OBS2', 'restored OBS2']);

    observation.cancel();
    seen.clear();
    await const Invoice(id: 'obs2', number: 'after cancel').save();
    expect(seen, isEmpty);
  });

  test('a model declared version: false writes without a version check', () async {
    await const Tally(id: 't', count: 1).save();
    final Tally stale = (await Tally.find('t'))!;
    await const Tally(id: 't', count: 2).save();
    await stale.copyWith(count: 3).save();
    expect((await Tally.find('t'))!.count, 3);
  });

  test('revert puts an order back as a new change, checked like any write', () async {
    await const Order(id: 'rev', userId: '7', note: 'one').save();
    await (await Order.find('rev'))!.copyWith(note: 'two').save();
    final Order read = (await Order.find('rev'))!;
    final List<DVHistoryEntry> log = await read.history();
    expect(log, hasLength(2));

    // Built by hand, it read nothing, so it cannot revert either.
    await expectLater(
      const Order(id: 'rev', userId: '7', note: 'two').revert(to: log.first),
      throwsA(isA<DVConflictError>()),
    );

    final DVRevertResult result = await read.revert(to: log.first);
    expect(result.unrestored, isEmpty);
    expect((await Order.find('rev'))!.note, 'one');
    expect(await (await Order.find('rev'))!.history(), hasLength(3));

    // `read` was read before the revert moved the row.
    await expectLater(read.revert(to: log.last), throwsA(isA<DVConflictError>()));
    expect((await Order.find('rev'))!.note, 'one');
  });

  test('relations: a key that names a model is a relation, loaded, included and enforced', () async {
    await const User(id: 'rel1', email: 'rel@example.com', nationalId: 'X-9').save();
    await const Order(id: 'rel-a', userId: 'rel1', note: 'a').save();
    await const Order(id: 'rel-b', userId: 'rel1', note: 'b').save();
    final User owner = (await User.find('rel1'))!;

    final List<Order> theirs = await Order.where((row) => row.user.equals(owner)).include((row) => [row.user]).all();
    expect(theirs.map((Order o) => o.id), unorderedEquals(<String>['rel-a', 'rel-b']));
    expect(theirs.every((Order o) => o.user.value?.email == 'rel@example.com'), isTrue);

    final Order lazy = (await Order.find('rel-a'))!;
    expect(() => lazy.user.value, throwsA(isA<DVRelationNotLoadedError>()));
    expect((await lazy.user.load())?.id, 'rel1');

    expect(await owner.orders.query.count(), 2);
    expect(await User.where((row) => row.orders.any((o) => o.note.equals('b'))).count(), 1);
    expect(await User.where((row) => row.id.equals('rel1') & row.orders.none((o) => o.note.equals('b'))).count(), 0);
    final List<User> withOrders = await User.where((row) => row.id.equals('rel1')).include((row) => [row.orders]).all();
    expect(withOrders.single.orders.items.length, 2);

    // The database refuses an order that points at nobody.
    await expectLater(const Order(id: 'rel-bad', userId: 'nobody', note: 'x').save(), throwsA(anything));
    expect(await Order.find('rel-bad'), isNull);
  });

  test('references: a model-typed field is a stored key, loaded with every read, enforced by a foreign key; embedded keeps JSON', () async {
    const Team red = Team(id: 'red', name: 'Red');
    const Team blue = Team(id: 'blue', name: 'Blue');
    await red.save();
    await blue.save();
    await const Member(id: 'm1', team: red, snapshot: red).save();
    await const Member(id: 'm2', team: blue, mentorTeam: red, snapshot: blue).save();

    final DVDatabaseAdapter db = const DVDatabase().adapter;
    final List<Map<String, Object?>> rows = await db.query('SELECT id, team, mentorTeam, snapshot FROM members ORDER BY id');
    expect(rows[0]['team'], 'red', reason: 'the column holds the key, not the model');
    expect(rows[1]['mentorTeam'], 'red');
    expect(rows[0]['mentorTeam'], isNull);
    expect('${rows[0]['snapshot']}', contains('"name":"Red"'), reason: 'embedded stays JSON text');

    final Member read = (await Member.find('m2'))!;
    expect(read.team.name, 'Blue', reason: 'loaded, typed, no await');
    expect(read.mentorTeam?.name, 'Red');

    final List<Member> all = await Member.query.orderBy((row) => [row.id.asc]).all();
    expect(all.map((Member m) => m.team.id), <String>['red', 'blue']);
    expect((await Member.where((row) => row.team.equals(blue)).all()).single.id, 'm2');
    expect((await Member.where((row) => row.mentorTeam.isNull).all()).single.id, 'm1');
    expect(await Member.where((row) => row.mentorTeam.isNotNull).count(), 1);
    // A condition on the related model, in one statement.
    expect((await Member.where((row) => row.team.has((t) => t.name.equals('Blue'))).all()).single.id, 'm2');

    // The database refuses a member of a team that does not exist.
    await expectLater(const Member(id: 'bad', team: Team(id: 'ghost', name: 'Ghost'), snapshot: red).save(), throwsA(anything));
    expect(await Member.find('bad'), isNull);

    // A soft-less delete of a team that has members is refused by the key.
    await expectLater(blue.destroy(), throwsA(anything));
  });

  test('history records the generated writes', () async {
    final Order order = (await Order.find('o1'))!;
    final List<DVHistoryEntry> log = await order.history();
    expect(log.map((DVHistoryEntry e) => e.version), <int>[1, 2, 3]);
    expect(log.last.changes['note']!.to, 'third');
  });

  test('an order moved to someone else between the walk and its write is not erased', () async {
    await const User(id: '55', email: 'cy@example.com', nationalId: 'X-3').save();
    await const Order(id: 'moving', userId: '55', note: 'cy').save();

    final Pausing paused = Pausing(db);
    paused.hold = (String sql, List<Object?> params) =>
        RegExp(r'^(DELETE FROM|UPDATE) "orders" ').hasMatch(sql) && params.contains('moving');
    final DVPrivacy privacy = DVPrivacy(
      models: dartvelPrivacyModels(paused),
      database: paused,
      signingKey: List<int>.filled(32, 7),
    );
    await privacy.ensureSchema();

    final Future<DVErasureResult> erasing = privacy.erase(subject: '55', reason: 'test');
    await paused.reached.future;
    // The walk has read the order as cy's. Before its write lands, the order
    // is handed to bob through the generated API.
    final Order mine = (await Order.find('moving'))!;
    await mine.copyWith(userId: '7', note: "bob's now").save();
    paused.proceed.complete();
    await erasing;

    final Order? after = await Order.find('moving');
    expect(after, isNotNull, reason: "bob's order was erased from a stale read");
    expect(after!.note, "bob's now");
    expect(after.userId, '7');
    expect(await User.find('55'), isNull, reason: 'the erasure did run');
  });
}
''';

final String _key = List<String>.filled(32, 'a7').join();

void main() {
  late Directory project;
  late String dbPath;
  late ProcessResult writes;
  late List<String> eraseOutput;
  int? eraseExit;

  setUpAll(() async {
    final Uri core =
        (await Isolate.resolvePackageUri(Uri.parse('package:dartvel_core/')))!;
    final String root = p.normalize(p.join(p.fromUri(core), '..', '..', '..'));
    project = Directory.systemTemp.createTempSync('dv_model_versions_');
    dbPath = p.join(project.path, 'app.db');

    void write(String path, String content) => File(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);

    write(p.join(project.path, 'lib', 'pages', 'index.page.dart'), _page);
    write(p.join(project.path, 'lib', 'models', 'user.dart'), _user);
    write(p.join(project.path, 'lib', 'models', 'order.dart'), _order);
    write(p.join(project.path, 'lib', 'models', 'invoice.dart'), _invoice);
    write(p.join(project.path, 'lib', 'models', 'tally.dart'), _tally);
    write(p.join(project.path, 'lib', 'models', 'team.dart'), _team);
    write(p.join(project.path, 'lib', 'models', 'member.dart'), _member);
    write(p.join(project.path, 'test', 'writes_test.dart'), _writes);
    write(p.join(project.path, 'pubspec.yaml'), '''
name: model_versions_probe
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
  material_ui: ^$dvMaterialUiVersion
  dartvel_core:
    path: ${p.join(root, 'packages', 'dartvel_core')}
  dartvel_flutter:
    path: ${p.join(root, 'packages', 'dartvel_flutter')}
dev_dependencies:
  flutter_test:
    sdk: flutter
dartvel:
  prodBackendHost: https://example.com
  database:
    provider: sqlite
    path: app.db
''');
    write(p.join(project.path, 'pubspec_overrides.yaml'), '''
dependency_overrides:
  dartvel_core:
    path: ${p.join(root, 'packages', 'dartvel_core')}
  dartvel_flutter:
    path: ${p.join(root, 'packages', 'dartvel_flutter')}
  dartvel_shelf:
    path: ${p.join(root, 'packages', 'dartvel_shelf')}
''');

    // The users table as the generator made it before generated models
    // carried a version, with a row already in it.
    final SqliteDVDatabaseAdapter old = SqliteDVDatabaseAdapter.file(dbPath);
    await old.execute(
        'CREATE TABLE users (id TEXT, email TEXT, nationalId TEXT)');
    await old.execute(
        "INSERT INTO users VALUES ('legacy', 'old@example.com', 'X-0')");
    old.close();

    await routes.generate(root_: project.path);
    await dvApplyMigrations(project.path);

    final ProcessResult resolved = await Process.run(
        'flutter', <String>['pub', 'get'],
        workingDirectory: project.path);
    if (resolved.exitCode != 0) {
      throw StateError('flutter pub get failed:\n${resolved.stderr}');
    }
    writes = await Process.run(
      'flutter',
      <String>[
        'test',
        '--reporter',
        'json',
        '--dart-define=DB=$dbPath',
        'test/writes_test.dart',
      ],
      workingDirectory: project.path,
    );

    eraseOutput = <String>[];
    await (CommandRunner<void>('dartvel', 'test')
          ..addCommand(PrivacyCommand(
            root: project.path,
            environment: <String, String>{'DARTVEL_PRIVACY_KEY': _key},
            interactive: false,
            readLine: () => null,
            out: eraseOutput.add,
            setExitCode: (int c) => eraseExit = c,
          )))
        .run(<String>[
      'privacy',
      'erase',
      '--subject',
      'user:1042',
      '--reason',
      'DSAR 17',
      '--yes',
    ]);
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  Future<List<Map<String, Object?>>> rows(String sql) async {
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(dbPath);
    try {
      return await db.query(sql);
    } finally {
      db.close();
    }
  }

  test('the generated API ran against the migrated tables as declared', () {
    final String output = '${writes.stdout}\n${writes.stderr}';
    final Map<int, String> names = <int, String>{};
    final Map<String, String> results = <String, String>{};
    bool? success;
    for (final String line in const LineSplitter().convert('${writes.stdout}')) {
      if (!line.startsWith('{')) continue;
      final Object? decoded = jsonDecode(line);
      if (decoded is! Map) continue;
      switch (decoded['type']) {
        case 'testStart':
          final Map<Object?, Object?> t =
              decoded['test']! as Map<Object?, Object?>;
          names[t['id']! as int] = '${t['name']}';
        case 'testDone':
          if (decoded['hidden'] == true) continue;
          final String? name = names[decoded['testID']];
          if (name != null) {
            results[name] =
                decoded['skipped'] == true ? 'skipped' : '${decoded['result']}';
          }
        case 'done':
          success = decoded['success'] == true;
      }
    }
    expect(results, <String, String>{
      'a row from before the version column is updated at version one':
          'success',
      'every generated write moves the version, and a stale save is refused':
          'success',
      'a model built by hand is refused over a stored row, and the row is kept':
          'success',
      'a model the writer created saves again at the version it wrote':
          'success',
      'an edit made in the generated form saves at the version it read':
          'success',
      'a soft-deleted invoice is marked, hidden, found withDeleted, and restored':
          'success',
      'observers see every write: a hook replaces, a veto writes nothing, '
          'after-hooks follow the stored change': 'success',
      'a model declared version: false writes without a version check':
          'success',
      'revert puts an order back as a new change, checked like any write':
          'success',
      'relations: a key that names a model is a relation, loaded, included and '
          'enforced': 'success',
      'references: a model-typed field is a stored key, loaded with every read, '
          'enforced by a foreign key; embedded keeps JSON': 'success',
      'history records the generated writes': 'success',
      'an order moved to someone else between the walk and its write is not '
          'erased': 'success',
    }, reason: output);
    expect(success, isTrue, reason: output);
  });

  test('dartvel privacy erase erases the subject from the generated tables',
      () async {
    final String printed = eraseOutput.join('\n');
    expect(eraseExit, isNot(1), reason: printed);
    expect(printed, isNot(contains('_dv_version')), reason: printed);

    // Ada's row is gone: nothing about her is held by law.
    expect(await rows("SELECT * FROM users WHERE id = '1042'"), isEmpty);

    // Ada's orders are gone, and so is every value their history held.
    expect(await rows("SELECT * FROM orders WHERE userId = '1042'"), isEmpty);
    expect(await rows("SELECT * FROM orders WHERE id IN ('o1', 'o2')"),
        isEmpty);
    expect(
      await rows("SELECT * FROM orders__history WHERE record_key IN ('o1', 'o2')"),
      isEmpty,
      reason: "the log still holds the erased orders' notes",
    );

    // Nobody else's.
    expect(await rows("SELECT * FROM orders WHERE id = 'o3'"), hasLength(1));
    final Map<String, Object?> bob =
        (await rows("SELECT * FROM users WHERE id = '7'")).single;
    expect(bob['nationalId'], 'X-2');
    expect(
      (await rows("SELECT ${DVRecordTable.versionColumn} AS v FROM users "
              "WHERE id = 'legacy'"))
          .single['v'],
      2,
    );
  });
}
